extends RefCounted

const Package := preload("res://formats/map_package.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const Graph := preload("res://nodes/height_graph.gd")
const PathCodec := preload("res://formats/bzn_paths.gd")
const BznText := preload("res://formats/bzn_text.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const Layouts := preload("res://formats/bzn_layouts.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Water := preload("res://formats/water_v5.gd")
const SkyEnv := preload("res://formats/sky_env.gd")
const Sculpt := preload("res://core/sculpt_layers.gd")
const ColorLayers := preload("res://core/color_layers.gd")
const ShapeLayers := preload("res://core/shape_layers.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const MaskClipboard := preload("res://core/mask_clipboard.gd")
const SlopeShapes := preload("res://core/slope_shapes.gd")
const VrvShapes := preload("res://core/vrv_shapes.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const MissionProfiles := preload("res://core/mission_profiles.gd")
const ObjectOrientation := preload("res://core/object_orientation.gd")
const HistoryClassifier := preload("res://core/history_classifier.gd")
const ProjectPaths := preload("res://core/project_paths.gd")
const HISTORY_LIMIT := 64
const MAX_EDITOR_ABS_HEIGHT := 100000.0
enum Brush { OFFSET, SMOOTH, FLATTEN, SPRAY }
enum BrushShape { SQUARE, CIRCLE, CONE, BELL }
enum MirrorDirection { MIN_X_TO_MAX_X, MAX_X_TO_MIN_X, MIN_Z_TO_MAX_Z, MAX_Z_TO_MIN_Z }

signal terrain_changed(region: Rect2i)
signal materials_changed(region: Rect2i, layer: int)
signal paths_changed
signal object_moved(view_index: int)
signal objects_changed
signal object_groups_changed
signal shape_layers_changed
signal shader_layers_changed
signal water_changed
signal profile_changed
signal environment_changed
signal tile_textures_changed
signal layers_changed(selected_index: int)
## Emitted when a semantic merge transaction changes the documented source
## identity (commit or its Undo/Redo). Callers re-bind external watchers to the
## identity the document now holds instead of assuming the disk version.
signal merge_state_changed

const WATER_LAYERS := 8
const WATER_BLOCK := 16

static var _next_document_id := 0

var document_id := 0
var package: Package
var base_heights := PackedFloat32Array()
var edits := {}
var path_edits := {}
var native_path_ids := {}
var asset_profile := ""
var engine_profile := "bzcc-2.0.185"
var mod_profile := "stock"
var mission_profile := "blank"
var profile_explicit := false
var detected_profile_info: Dictionary = {}
var mission_dll_override := ""
var has_mission_dll_override := false
var environment_edits: Dictionary = {}
var tile_texture_edits: Dictionary = {}
var object_edits := {}
var object_label_edits := {}
var object_odf_edits := {}
var object_additions: Array = []
var object_removals := {}
# Editor-only logical groups. They organize object selection and visibility for the
# author; no native BZN parent/group pointer is invented or exported. Membership uses
# stable tokens ("base:<index>" / "add:<id>"), not transient view indices.
const MAX_OBJECT_GROUPS := 512
const MAX_GROUP_MEMBERS := 65536
var object_groups: Array[Dictionary] = []
var next_group_uid := 1
# Non-destructive Slope/Shape authoring layers: parameters with a stable UID,
# composed as deltas over the committed terrain. They stay editor state until an
# explicit Bake or a staged native export.
var shape_layers: Array = []
var next_shape_uid := 1
var shape_revision := 0
# Editor-only logical groups for terrain authoring layers, plus a transient Solo
# preview (never saved, never exported: export always composes all enabled layers).
const MAX_SHAPE_GROUPS := 128
var shape_groups: Array[Dictionary] = []
var next_shape_group_uid := 1
var shape_solo_uid := 0
var _shape_export_error := ""
# Non-destructive Procedural Terrain Shader Graph layers (SAIHANDOFF-2 W9: R21).
const MAX_SHADER_LAYERS := 16
var shader_layers: Array = []
var next_shader_uid := 1
var shader_revision := 0
## NS17 Wave G (T-245): transient shader-layer solo mirrors shape/sculpt/
## color solo. Preview composition honors it; export/bake never do.
var shader_solo_uid := 0
var _shader_export_error := ""
var _shader_compose_cache_key := ""
var _shader_compose_cache: Dictionary = {}
# View indices are resolved through a cached list of surviving base objects. Rebuilding
# that list per lookup made every object query O(N) and every marker pass O(N^2);
# the cache is invalidated by every removal-set mutation (see _invalidate_object_views).
var _object_view_bases := PackedInt32Array()
var _object_view_bases_valid := false
var _object_view_bases_count := -1
var next_object_id := 1
var water_edits := {}
var water_heights := {}
var water_base := {}
var water_stroke := {}
var water_stroke_active := false
var water_stroke_layer := -1
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
# Derived, session-only layer-local history index (read-only filter first).
const HISTORY_JOURNAL_LIMIT := 128
var history_journal: Array[Dictionary] = []
var _history_next_id := 1
var stroke := {}
var stroke_weights := {}
var stroke_exact := {}
var stroke_tick := 0
var stroke_active := false
var stroke_layer := Terrain.Layer.HEIGHT
var layers: Array = [Graph.layer()]
var layer_uids: Array[int] = [1]
var next_layer_id := 2
var layer_stack_revision := 0
var sculpt_layers: Array = []
## NS16 F (T-230): transient solo previews mirror shape solo; never exported/saved.
var sculpt_solo_uid := 0
var next_sculpt_uid := 1
var active_sculpt_uid := -1
var sculpt_revision := 0
var sculpt_stroke_active := false
var sculpt_mask_stroke_active := false
var _sculpt_mask_before: Array = []
var _sculpt_mask_uid := -1
var _sculpt_mask_journal := {}
var _sculpt_mask_journal_present := {}
var _sculpt_mask_restore_preview := false
var _sculpt_stroke_before: Array = []
var _sculpt_stroke_uid := -1
var _sculpt_stroke_touched := false
var _sculpt_live_preview := false
var _sculpt_live_base := {}
var _sculpt_composition_active := false
var _sculpt_opacity_preview_uid := -1
var _sculpt_opacity_preview_value := NAN
var _sculpt_opacity_restore_preview := false
signal sculpt_layers_changed(selected_uid: int)
var color_layers: Array = []
var color_solo_uid := 0
var next_color_uid := 1
var active_color_uid := -1
var color_revision := 0
var color_stroke_active := false
var color_mask_stroke_active := false
var _color_mask_before: Array = []
var _color_mask_uid := -1
var _color_stroke_before: Array = []
var _color_stroke_uid := -1
var _color_stroke_touched := false
var _color_stroke_sample_value: Dictionary = {}
var _color_stroke_coverage: Dictionary = {}
var _color_live_preview := false
var _color_composition_active := false
var _color_opacity_preview_uid := -1
var _color_opacity_preview_value := NAN
signal color_layers_changed(selected_uid: int)
## Emitted when the editor-only visualization context ends without a layer stack
## change (Gray View exit, history step that removed the displayed mask), so the
## workspace owner mirror and the Gray checkboxes can follow the document.
signal preview_state_changed
var preview_before := {}
var preview_after := {}
var preview_owner := ""
var preview_source_revision := ""
var preview_sculpt_revision := -1
var preview_generation := 0
var _grayscale_mask_active := false
var _grayscale_domain := ""
var _grayscale_uid := -1
var _grayscale_restore_owner := ""
var _grayscale_restore_values: Dictionary = {}
var _grayscale_restore_materials: Dictionary = {}
var _grayscale_restore_color := false
var _grayscale_restore_sculpt := false
var edit_revision := 0
## Recovery provenance for the currently open document. Empty means this is an
## ordinary project/native load. `embedded-baseline` means the pre-conflict bytes
## came from the artifact itself, `sidecar-baseline` means they came from its
## content-addressed blob folder, and `observed-fallback` means the legacy path
## had to read the live source because the artifact carried no complete baseline.
var recovery_baseline := ""
var recovery_edit_generation := 0
## Explicit outcome of the recovery artifact that produced this document. An
## artifact can be PARTIAL while still opening through the observed-bytes path;
## that must never be mistaken for a complete independent recovery.
var recovery_classification := ""
var recovery_reason := ""
var recovery_dependencies: Array = []
## The uncommitted Node Graph draft a recovery artifact captured, in the same
## shape the autosave sidecar uses. Empty for an ordinary or draft-free load.
## The editor offers it as a draft and never commits it automatically.
var recovered_studio_draft: Dictionary = {}
var error := ""

## Editor-side editing constraint, never serialized into native TER or BZMAG.
## Half-open sample bounds. An empty rectangle means "no constraint".
var mask_selection_rect := Rect2i()
var mask_selection_enabled := false
var mask_selection_inverted := false


func set_mask_selection(rect: Rect2i, enabled: bool) -> bool:
	if package == null:
		return fail("Open a map before constraining mask painting.")
	if has_active_edit_gesture():
		return fail("Finish the current gesture before changing the mask selection.")
	if not enabled:
		mask_selection_rect = Rect2i()
		mask_selection_enabled = false
		mask_selection_inverted = false
		return true
	var full := Rect2i(0, 0, package.terrain.dimensions.x, package.terrain.dimensions.y)
	var clipped := rect.intersection(full)
	if not clipped.has_area():
		mask_selection_rect = Rect2i()
		mask_selection_enabled = false
		mask_selection_inverted = false
		return true
	mask_selection_rect = clipped
	mask_selection_enabled = true
	mask_selection_inverted = false
	return true


func invert_mask_selection() -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current gesture before inverting the mask selection.")
	if not mask_selection_enabled or not mask_selection_rect.has_area():
		return fail("Draw a mask selection before inverting it.")
	if mask_selection_inverted:
		mask_selection_inverted = false
		return true
	var full := Rect2i(0, 0, package.terrain.dimensions.x, package.terrain.dimensions.y)
	if mask_selection_rect == full:
		mask_selection_inverted = true
		mask_selection_enabled = true
		return true
	var inverted: Array[Rect2i] = []
	var left := Rect2i(0, 0, mask_selection_rect.position.x, full.size.y)
	var right := Rect2i(mask_selection_rect.end.x, 0, full.end.x - mask_selection_rect.end.x, full.size.y)
	var top := Rect2i(mask_selection_rect.position.x, 0, mask_selection_rect.size.x, mask_selection_rect.position.y)
	var bottom := Rect2i(mask_selection_rect.position.x, mask_selection_rect.end.y,
		mask_selection_rect.size.x, full.end.y - mask_selection_rect.end.y)
	for part in [left, right, top, bottom]:
		if part.has_area():
			inverted.append(part)
	if inverted.size() == 1:
		mask_selection_rect = inverted[0]
		mask_selection_enabled = true
		mask_selection_inverted = false
		return true
	# A ring cannot be a single rectangle; represent its complement as the
	# original rect plus a flag so sample filtering stays exact.
	mask_selection_inverted = true
	mask_selection_enabled = true
	return true


func sample_in_mask_selection(x: int, z: int) -> bool:
	if not mask_selection_enabled or not mask_selection_rect.has_area():
		return true
	var inside := mask_selection_rect.has_point(Vector2i(x, z))
	return not inside if mask_selection_inverted else inside


func _init() -> void:
	_next_document_id += 1
	document_id = _next_document_id


## Single admission check for operations that must never serialize a partial
## user gesture. Covers terrain, water and sculpt brush transactions as well as
## object/path drags tracked by the editor through `external_transaction`.
var external_transaction := false

func has_active_edit_transaction() -> bool:
	return stroke_active or water_stroke_active or sculpt_stroke_active or sculpt_mask_stroke_active or color_stroke_active or color_mask_stroke_active or external_transaction


## Staged numeric gestures own the document until their explicit commit/cancel.
## Structural layer mutations must not serialize against a partly edited value.
func has_active_edit_gesture() -> bool:
	return has_active_edit_transaction() or has_staged_opacity_gesture()


## A staged opacity gesture belongs to the document, not to its domain: the
## other domain's strokes and any second gesture must refuse while one is open.
func has_staged_opacity_gesture() -> bool:
	return _color_opacity_preview_uid >= 0 or _sculpt_opacity_preview_uid >= 0


## Structural document mutations (Paths, Objects, Mission, Environment) must
## refuse a staged gesture even when its preview buffer is still empty. They
## also inherit the existing preview-context refusal: a live visualization owns
## the surface until its owner releases it.
func _admit_document_mutation(action: String) -> bool:
	if has_active_edit_gesture():
		return fail("Finish the current edit gesture before %s." % action)
	if has_active_preview_context():
		return fail("Clear the current preview before %s." % action)
	return true


## Preview publication is owner-aware. Own gestures may refresh their own
## visualization; foreign tools, active strokes and Grayscale View may not
## replace it. Refusal happens before any buffer is cleared.
func _admit_preview_request(owner: String) -> bool:
	if package == null or has_active_edit_transaction():
		return false
	if _grayscale_mask_active and owner != "mask_grayscale":
		return false
	# An opacity gesture belongs to exactly one domain. A sibling domain's
	# visualization may not capture the document even though it is also an
	# opacity owner; the active gesture's own publication stays admissible.
	if _color_opacity_preview_uid >= 0 and owner != "color":
		return false
	if _sculpt_opacity_preview_uid >= 0 and owner != "sculpt":
		return false
	return true


## Tool-owned terrain previews may replace their own earlier preview, but must
## never silently capture a composition, Grayscale View or another tool's
## preview. The check runs before the candidate is published or buffers cleared.
func _admit_tool_preview(owner: String) -> bool:
	if not _admit_preview_request(owner):
		return false
	return not has_active_preview_context() or preview_owner == owner


## Clears transient editing/session state that must never survive a document
## switch or a reused MapDocument instance. Only called once the new package
## has been opened successfully by open().
func _reset_session_state() -> void:
	undo_stack.clear()
	redo_stack.clear()
	history_journal.clear()
	_history_next_id = 1
	stroke = {}
	stroke_weights = {}
	stroke_exact = {}
	stroke_tick = 0
	stroke_active = false
	stroke_layer = Terrain.Layer.HEIGHT
	preview_before = {}
	preview_after = {}
	preview_owner = ""
	preview_source_revision = ""
	preview_sculpt_revision = -1
	preview_generation += 1
	_reset_grayscale_state()
	mask_selection_rect = Rect2i()
	mask_selection_enabled = false
	mask_selection_inverted = false
	external_transaction = false


func open(path: String) -> bool:
	error = ""
	var source := path
	var saved: Dictionary = {}
	var artifact_dir := ""
	if path.get_extension().to_lower() == "bzmag":
		artifact_dir = path.get_base_dir()
		var input := FileAccess.open(path, FileAccess.READ)
		if input == null or input.get_length() > 64 * 1024 * 1024:
			return fail("Could not read bounded project file.")
		var project_text := input.get_as_text()
		input.close()
		var project_parser := JSON.new()
		var data: Variant = project_parser.data if project_parser.parse(project_text) == OK else null
		if not data is Dictionary or RecoveryState._as_int(data.get("schema", 0)) not in [1, 2] or not data.get("source") is String or not data.get("files") is Dictionary or not data.get("edits") is Dictionary:
			return fail("Invalid BZMAG project schema.")
		if data.has("recovery") and not data["recovery"] is bool:
			return fail("Invalid BZMAG recovery flag.")
		if RecoveryState._as_bool(data.get("recovery", false)) and RecoveryState._as_int(data.get("schema", 0)) != 2:
			return fail("Invalid recovery snapshot schema.")
		saved = data
		source = ProjectPaths.resolve_path(path, String(saved["source"]))
		if source.is_empty() or source.get_extension().to_lower() != "bzn":
			return fail("Project source must resolve to a BZN path.")
	recovery_baseline = ""
	recovery_edit_generation = 0
	recovery_classification = ""
	recovery_reason = ""
	recovery_dependencies = []
	recovered_studio_draft = {}
	native_path_ids.clear()
	asset_profile = ""
	engine_profile = "bzcc-2.0.185"
	mod_profile = "stock"
	mission_profile = "blank"
	profile_explicit = false
	detected_profile_info = {}
	mission_dll_override = ""
	has_mission_dll_override = false
	environment_edits = {}
	tile_texture_edits = {}
	object_edits = {}
	object_additions = []
	object_removals = {}
	_invalidate_object_views()
	next_object_id = 1
	water_edits = {}
	water_heights = {}
	water_base = {}
	edits.clear()
	path_edits.clear()
	water_stroke = {}
	water_stroke_active = false
	water_stroke_layer = -1
	object_label_edits = {}
	object_odf_edits = {}
	layers = [Graph.layer()]
	layer_uids.clear()
	next_layer_id = 1
	layer_stack_revision = 0
	shader_layers.clear()
	next_shader_uid = 1
	shader_revision = 0
	shader_solo_uid = 0
	_shader_export_error = ""
	_shader_compose_cache_key = ""
	_shader_compose_cache.clear()
	sculpt_layers.clear()
	next_sculpt_uid = 1
	active_sculpt_uid = -1
	sculpt_revision = 0
	color_layers.clear()
	next_color_uid = 1
	active_color_uid = -1
	color_revision = 0
	color_stroke_active = false
	color_mask_stroke_active = false
	_color_mask_before = []
	_color_mask_uid = -1
	_color_stroke_before = []
	_color_stroke_uid = -1
	_color_stroke_touched = false
	_color_stroke_sample_value = {}
	_color_stroke_coverage = {}
	_color_live_preview = false
	_color_composition_active = false
	_color_opacity_preview_uid = -1
	_color_opacity_preview_value = NAN
	preview_owner = ""
	preview_source_revision = ""
	preview_sculpt_revision = -1
	preview_generation += 1
	_reset_grayscale_state()
	sculpt_stroke_active = false
	sculpt_mask_stroke_active = false
	_sculpt_mask_before = []
	_sculpt_mask_uid = -1
	_sculpt_mask_journal = {}
	_sculpt_mask_journal_present = {}
	_sculpt_mask_restore_preview = false
	_sculpt_stroke_before = []
	_sculpt_stroke_uid = -1
	_sculpt_stroke_touched = false
	_sculpt_live_preview = false
	_sculpt_live_base = {}
	_sculpt_composition_active = false
	_sculpt_opacity_preview_uid = -1
	_sculpt_opacity_preview_value = NAN
	_sculpt_opacity_restore_preview = false
	package = Package.new()
	var recovery_load := ""
	var recovery_classification_now := RecoveryState.CLASSIFICATION_NOT_RECOVERY
	var recovery_reason_now := ""
	var recovery_dependencies_now: Array = []
	if not saved.is_empty() and RecoveryState._as_bool(saved.get("recovery", false)):
		# A recovery snapshot may carry the immutable original bytes the edits
		# were made against. Loading those (never the live folder) is the only
		# way indexed object/path edits cannot land on a different identity after
		# an external replacement, deletion or reordering.
		var baseline: Variant = saved.get("baseline", null)
		if baseline is Dictionary and not (baseline as Dictionary).get("complete") is bool:
			return fail("Invalid recovery baseline completeness.")
		if baseline is Dictionary and RecoveryState._as_bool((baseline as Dictionary).get("complete", false)):
			var decoded := RecoveryState.decode_baseline(baseline, artifact_dir)
			if not bool(decoded.get("ok", false)):
				return fail(String(decoded.get("error", "Recovery baseline is unusable.")))
			var baseline_classification := RecoveryState.classify_baseline(baseline)
			recovery_classification_now = String(baseline_classification.get("classification", RecoveryState.CLASSIFICATION_FAILED))
			if recovery_classification_now == RecoveryState.CLASSIFICATION_FAILED:
				return fail(String(baseline_classification.get("reason", "Recovery baseline is unusable.")))
			var declared_baseline_identity := RecoveryState._as_string(saved.get("baselineIdentity", ""))
			var identity_original: Variant = saved.get("originalFiles", null)
			if not identity_original is Dictionary or (identity_original as Dictionary).is_empty():
				return fail("A complete recovery artifact must carry its original member identities.")
			if not RecoveryState.valid_identity_digest(declared_baseline_identity):
				return fail("A complete recovery artifact must carry its baseline identity.")
			if RecoveryState.baseline_identity(identity_original as Dictionary, baseline as Dictionary) != declared_baseline_identity:
				return fail("Recovery baseline identity does not match its contents.")
			# The identity digest binds the recorded sets to each other, not to the
			# original package: an artifact that names an unsafe member, collides by
			# case or reclassifies an editable member as external is refused before
			# any of those names can reach package.files.
			var manifest_problem := RecoveryState.original_manifest_problem(identity_original, baseline)
			if not manifest_problem.is_empty():
				return fail(manifest_problem)
			recovery_reason_now = String(baseline_classification.get("reason", ""))
			recovery_dependencies_now = Array(baseline_classification.get("dependencies", []))
			var members: Dictionary = decoded.get("members", {})
			if not package.open_members(source, members):
				return fail(package.error)
			var original: Variant = saved.get("originalFiles", {})
			if original is Dictionary and not (original as Dictionary).is_empty():
				for name: String in package.files:
					if (original as Dictionary).has(name):
						var recorded: Variant = (original as Dictionary)[name]
						if not recorded is String:
							return fail("Recovery baseline carries a malformed original member identity: " + name)
						if String(recorded) != String(package.files[name]):
							return fail("Recovery baseline disagrees with the recorded original member " + name + ".")
				# Members the baseline deliberately does not embed (image and code
				# companions) keep their recorded identity so an ordinary save still
				# notices a later external change to them.
				for name: String in original:
					if not package.files.has(name):
						var recorded: Variant = (original as Dictionary)[name]
						if not recorded is String:
							return fail("Recovery baseline carries a malformed original member identity: " + name)
						package.files[name] = String(recorded)
			recovery_load = "sidecar-baseline" if RecoveryState._as_string((baseline as Dictionary).get("schema", "")) == RecoveryState.BASELINE_SCHEMA_SIDECAR else "embedded-baseline"
		else:
			if not package.open(source):
				return fail(package.error)
			recovery_load = "observed-fallback"
			var baseline_state := RecoveryState.classify_baseline(baseline)
			recovery_classification_now = RecoveryState.CLASSIFICATION_PARTIAL
			recovery_reason_now = String(baseline_state.get("reason", "Recovery baseline is missing or partial."))
	else:
		if not package.open(source):
			return fail(package.error)
	var terrain := package.terrain
	base_heights = terrain.heights.duplicate()
	object_groups.clear()
	next_group_uid = 1
	shape_layers.clear()
	next_shape_uid = 1
	shape_revision = 0
	shape_groups.clear()
	next_shape_group_uid = 1
	shape_solo_uid = 0
	sculpt_solo_uid = 0
	color_solo_uid = 0
	shader_solo_uid = 0
	_shape_export_error = ""
	history_journal.clear()
	_history_next_id = 1
	detected_profile_info = ModRegistry.detect_map_profiles(package)
	mod_profile = String(detected_profile_info.get("recommendedMod", "stock"))
	mission_profile = String(detected_profile_info.get("recommendedMission", "blank"))
	profile_explicit = false
	if not saved.is_empty():
		if RecoveryState._as_bool(saved.get("recovery", false)):
			# A recovery snapshot deliberately records an externally changed source.
			# An embedded baseline is self-contained; the legacy fallback opens the
			# live source and therefore still has to match the observed bytes.
			if recovery_load == "observed-fallback":
				var observed: Dictionary = saved.get("observedFiles", {})
				if observed.is_empty() or observed != package.files:
					return fail("Recovery snapshot does not match the current external source and carries no complete baseline.")
		elif saved["files"] != package.files:
			return fail("Project source revisions differ from the saved project.")
		var saved_profile: Variant = saved.get("assetProfile", "")
		var deps_block: Variant = saved.get("dependencies", null)
		if deps_block != null and not deps_block is Dictionary:
			return fail("Invalid project dependencies metadata.")
		if deps_block is Dictionary and saved_profile is String and String(saved_profile).is_empty():
			saved_profile = deps_block.get("assetProfile", "")
		if not valid_asset_profile(saved_profile):
			return fail("The project asset profile must be a JSON path.")
		if RecoveryState._as_bool(saved.get("recovery", false)):
			# Recovery fingerprints cover the exact persisted assetProfile string;
			# keep its legacy representation (runtime path resolution still works).
			asset_profile = String(saved_profile) if saved_profile is String else ""
		else:
			asset_profile = ProjectPaths.resolve_asset_profile(path, String(saved_profile)) if saved_profile is String else ""
		if saved.has("target"):
			if not read_target_profile(saved["target"]):
				return false
		if saved.has("missionDllOverride"):
			var saved_dll: Variant = saved["missionDllOverride"]
			if not valid_mission_dll_name(saved_dll):
				return fail("Invalid saved mission DLL override.")
			mission_dll_override = String(saved_dll).strip_edges()
			has_mission_dll_override = mission_dll_override != String(package.mission_dll)
		var graph := Graph.new()
		if not saved.get("layers", layers) is Array or not graph.validate_stack(saved.get("layers", layers)):
			return fail("Invalid node stack. " + graph.error)
		layers = saved.get("layers", layers).map(Graph.normalize_layer)
		if saved.has("layerUids"):
			var raw_uids: Variant = saved["layerUids"]
			if not raw_uids is Array or (raw_uids as Array).size() != layers.size():
				return fail("Invalid saved layer identity metadata.")
			var seen_uids := {}
			for raw_uid in (raw_uids as Array):
				if not (raw_uid is int or raw_uid is float) or not is_finite(float(raw_uid)):
					return fail("Invalid saved layer identity metadata.")
				var uid_number := float(raw_uid)
				if uid_number <= 0.0 or uid_number != floorf(uid_number) or uid_number > ColorLayers.MAX_UID:
					return fail("Invalid saved layer identity metadata.")
				var uid := int(uid_number)
				if seen_uids.has(uid):
					return fail("Invalid saved layer identity metadata.")
				seen_uids[uid] = true
				layer_uids.append(uid)
				next_layer_id = maxi(next_layer_id, uid + 1)
		if saved.has("sculptLayers"):
			var raw_sculpt: Variant = saved["sculptLayers"]
			if not raw_sculpt is Array:
				return fail("Invalid sculpt layer metadata.")
			if not Sculpt.validate_stack_raw(raw_sculpt as Array, base_heights.size()):
				return fail("Malformed sculpt layer payload rejected before normalization.")
			for item in (raw_sculpt as Array):
				if not item is Dictionary:
					return fail("Invalid sculpt layer record.")
				var clean := Sculpt.normalize(item as Dictionary)
				if int(clean["uid"]) <= 0 or next_sculpt_uid <= int(clean["uid"]):
					next_sculpt_uid = int(clean["uid"]) + 1
				sculpt_layers.append(clean)
			if not Sculpt.validate_stack(sculpt_layers, base_heights.size()):
				return fail("Invalid sculpt layer deltas.")
			if not sculpt_layers.is_empty():
				active_sculpt_uid = int((sculpt_layers[0] as Dictionary)["uid"])
		if saved.has("activeSculptUid"):
			var saved_active: Variant = saved["activeSculptUid"]
			if saved_active == null:
				active_sculpt_uid = -1
			elif not (saved_active is int or saved_active is float):
				return fail("Invalid saved active sculpt selection.")
			else:
				var active_number := float(saved_active)
				if not is_finite(active_number) or active_number != floorf(active_number) or absf(active_number) > 9007199254740992.0:
					return fail("Invalid saved active sculpt selection.")
				var saved_active_uid := int(active_number)
				if saved_active_uid == -1:
					active_sculpt_uid = -1
				elif saved_active_uid <= 0 or sculpt_index_by_uid(saved_active_uid) < 0:
					return fail("Invalid saved active sculpt selection.")
				else:
					active_sculpt_uid = saved_active_uid
		if saved.has("colorLayers"):
			var raw_color: Variant = saved["colorLayers"]
			if not raw_color is Array:
				return fail("Invalid color layer metadata.")
			if not ColorLayers.validate_stack_raw(raw_color as Array, terrain.heights.size()):
				return fail("Malformed color layer payload rejected before normalization.")
			for item in (raw_color as Array):
				var clean := ColorLayers.normalize(item as Dictionary)
				if int(clean["uid"]) <= 0 or next_color_uid <= int(clean["uid"]):
					next_color_uid = int(clean["uid"]) + 1
				color_layers.append(clean)
			if not ColorLayers.validate_stack(color_layers, terrain.heights.size()):
				return fail("Invalid color layer samples.")
			if not color_layers.is_empty():
				active_color_uid = int((color_layers[0] as Dictionary)["uid"])
		if saved.has("activeColorUid"):
			var saved_color_active: Variant = saved["activeColorUid"]
			if saved_color_active == null:
				active_color_uid = -1
			elif not (saved_color_active is int or saved_color_active is float):
				return fail("Invalid saved active color selection.")
			else:
				var color_number := float(saved_color_active)
				if not is_finite(color_number) or color_number != floorf(color_number) or absf(color_number) > ColorLayers.MAX_UID:
					return fail("Invalid saved active color selection.")
				var saved_color_uid := int(color_number)
				if saved_color_uid == -1:
					active_color_uid = -1
				elif saved_color_uid <= 0 or color_index_by_uid(saved_color_uid) < 0:
					return fail("Invalid saved active color selection.")
				else:
					active_color_uid = saved_color_uid
		for key: String in saved["edits"]:
			var value: Variant = saved["edits"][key]
			var index := key.to_int()
			if not key.is_valid_int() or str(index) != key or index < 0 or index >= base_heights.size() or not (value is float or value is int) or not is_finite(value) or absf(value) > MAX_EDITOR_ABS_HEIGHT:
				return fail("Invalid project height edit.")
			set_height(index, value)
		if not read_material_edits(saved.get("colorEdits", {}), Terrain.Layer.COLOR) or not read_material_edits(saved.get("tileEdits", {}), Terrain.Layer.TILES):
			return false
		if not read_weight_edits(saved.get("weightEdits", {})):
			return false
		if not read_path_edits(saved.get("pathEdits", {})):
			return false
		if not read_object_edits(saved.get("objectEdits", {})):
			return false
		if not read_object_label_edits(saved.get("objectLabelEdits", {})):
			return false
		if not read_object_odf_edits(saved.get("objectOdfEdits", {})):
			return false
		if not read_object_removals(saved.get("objectRemovals", [])):
			return false
		if not read_object_additions(saved.get("objectInserts", [])):
			return false
		if not read_object_groups(saved.get("objectGroups", []), saved.get("nextGroupUid", 1)):
			return false
		if not read_shape_layers(saved.get("shapeLayers", []), saved.get("nextShapeUid", 1)):
			return false
		if not read_shape_groups(saved.get("shapeGroups", []), saved.get("nextShapeGroupUid", 1)):
			return false
		if not read_shader_layers(saved.get("shaderLayers", []), saved.get("nextShaderUid", 1)):
			return false
		if not read_water_edits(saved.get("waterEdits", {})):
			return false
		if saved.has("environmentEdits"):
			var raw_env: Variant = saved["environmentEdits"]
			if raw_env is Dictionary and not (raw_env as Dictionary).is_empty() and not can_edit_environment():
				return fail("Invalid project environment edits: " + String(package.sky_env.get("writeRefusalReason", "Map does not have a verified writable native .SKY layout.")))
			var base_env_fields: Dictionary = package.sky_env.get("fields", {}) if package != null else {}
			var env_err := SkyEnv.validate_edits(raw_env, base_env_fields)
			if not env_err.is_empty():
				return fail("Invalid project environment edits: " + env_err)
			environment_edits = (raw_env as Dictionary).duplicate(true)
		if saved.has("tileTextureEdits"):
			var raw_tt: Variant = saved["tileTextureEdits"]
			if not raw_tt is Dictionary:
				return fail("Invalid project tile texture overrides.")
			for k_v in (raw_tt as Dictionary):
				var ks := String(k_v).strip_edges()
				if not ks.is_valid_int():
					return fail("Invalid project tile texture override slot.")
				var slot := ks.to_int()
				if str(slot) != ks or slot < 0 or slot >= 16:
					return fail("Invalid project tile texture override slot.")
				var tile_value: Variant = (raw_tt as Dictionary)[k_v]
				if not tile_value is String:
					return fail("Invalid project tile texture override.")
				var clean_tile := String(tile_value).strip_edges().trim_prefix('"').trim_suffix('"')
				if not valid_tile_texture_name(clean_tile):
					return fail("Invalid project tile texture override.")
				if not clean_tile.is_empty():
					tile_texture_edits[slot] = clean_tile
	if RecoveryState._as_bool(saved.get("recovery", false)):
		if saved.has("recoveryClassification") and not saved["recoveryClassification"] is String:
			return fail("Invalid recovery classification field.")
		if saved.has("editGeneration") and RecoveryState._as_int(saved["editGeneration"]) < 0:
			return fail("Invalid recovery edit generation.")
		if saved.has("stateFingerprint") and not saved["stateFingerprint"] is String:
			return fail("Invalid recovery fingerprint field.")
		var declared_classification := RecoveryState._as_string(saved.get("recoveryClassification", ""))
		if not declared_classification.is_empty() and declared_classification != recovery_classification_now:
			return fail("Recovery snapshot classification disagrees with its baseline.")
		recovery_baseline = recovery_load
		recovery_edit_generation = RecoveryState._as_int(saved.get("editGeneration", 0))
		recovery_classification = recovery_classification_now
		recovery_reason = recovery_reason_now
		recovery_dependencies = recovery_dependencies_now
		# A authored recovery artifact proves its own completeness: the fingerprint
		# it records must match its contents AND the state this load reproduced.
		# A legacy artifact without a fingerprint keeps the historical validation.
		var saved_studio_draft: Dictionary = {}
		var draft_value: Variant = saved.get("studioDraft", null)
		if draft_value is Dictionary:
			saved_studio_draft = (draft_value as Dictionary).duplicate(true)
		elif draft_value != null:
			return fail("Recovery snapshot studio draft is malformed.")
		var declared_fingerprint := RecoveryState._as_string(saved.get("stateFingerprint", ""))
		if not declared_fingerprint.is_empty():
			if RecoveryState.fingerprint(saved) != declared_fingerprint:
				return fail("Recovery snapshot is corrupt: its state fingerprint does not match its contents.")
			if RecoveryState.document_fingerprint(self, saved_studio_draft) != declared_fingerprint:
				return fail("Recovery snapshot does not reproduce the saved editor state.")
			# The draft travels only inside a fingerprint-verified artifact; a
			# legacy artifact without one is never trusted to carry user state.
			recovered_studio_draft = saved_studio_draft
	elif not package.check_sources():
		return fail(package.error)
	ensure_layer_uids()
	_reset_session_state()
	layer_stack_revision += 1
	edit_revision += 1
	return true


func recovery_state_fingerprint(studio_draft: Dictionary = {}) -> String:
	return RecoveryState.document_fingerprint(self, studio_draft)


const SOUND_POINT_ODF := "vrv_sndpoint"


static func is_sound_point_odf(odf: String) -> bool:
	var stem := odf.strip_edges().to_lower()
	if stem.ends_with(".odf"):
		stem = stem.substr(0, stem.length() - 4)
	return stem == SOUND_POINT_ODF


static func valid_object_label(label: String) -> bool:
	if label.length() > 128:
		return false
	for i in label.length():
		var code := label.unicode_at(i)
		if code < 32 or code > 126:
			return false
	return true


## A tile texture override is written verbatim into a quoted TRN value on
## export, so it must be a plain filename leaf: no quotes, path separators,
## control characters or drive/stream colons. Empty means "no override".
static func valid_tile_texture_name(clean: String) -> bool:
	if clean.length() > 128:
		return false
	if clean.is_empty():
		return true
	if clean in [".", ".."]:
		return false
	for i in clean.length():
		var code := clean.unicode_at(i)
		if code < 32 or code == 127:
			return false
		var ch := clean[i]
		if ch in ["/", "\\", ":", "\""]:
			return false
	return true


func object_is_sound_point(view: int) -> bool:
	return valid_view_object(view) and is_sound_point_odf(object_odf(view))


func sound_point_views() -> Array[int]:
	var result: Array[int] = []
	for view in object_count():
		if object_is_sound_point(view):
			result.append(view)
	return result


static func sound_point(label: String) -> Dictionary:
	# VRV sound points are plain BZN objects of vrv_sndpoint whose label carries
	# vrvsnd:<sound>:<volume>:<range>:<interval>:<jitter>:<pitch>:<near>
	# (VRV src/shared/SoundPoints.h). Playback stays VRV-managed.
	if not label.begins_with("vrvsnd:"):
		return {}
	var parts := label.split(":")
	if parts.size() != 8:
		return {}
	var sound := parts[1]
	if sound.is_empty() or sound.length() > 48:
		return {}
	for character in sound:
		if not (character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-."):
			return {}
	var extension := sound.get_extension().to_lower()
	if extension != "wav" and extension != "ogg":
		return {}
	var values: Array[int] = []
	for index in range(2, 8):
		if not parts[index].is_valid_int():
			return {}
		values.append(int(parts[index]))
	return {"odf": "vrv_sndpoint", "sound": sound, "volume": values[0], "range": values[1],
		"interval": values[2], "jitter": values[3], "pitch": values[4], "near": values[5]}


static func format_sound_point(settings: Dictionary) -> Dictionary:
	var sound := String(settings.get("sound", "")).strip_edges()
	if sound.is_empty() or sound.length() > 48:
		return {"label": "", "error": "Enter a sound filename between 1 and 48 characters."}
	for character in sound:
		if not (character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-."):
			return {"label": "", "error": "Sound filename may only use A-Z, 0-9, '_', '-' and '.'."}
	var extension := sound.get_extension().to_lower()
	if extension != "wav" and extension != "ogg":
		return {"label": "", "error": "Sound filename must end with .wav or .ogg."}
	var volume := clampi(int(settings.get("volume", 70)), 0, 100)
	var rng := clampi(int(settings.get("range", 150)), 10, 2000)
	var interval := clampi(int(settings.get("interval", 0)), 0, 600)
	var jitter := clampi(int(settings.get("jitter", 0)), 0, 100)
	var pitch := clampi(int(settings.get("pitch", 100)), 25, 200)
	var near := clampi(int(settings.get("near", 20)), 0, 90)
	return {
		"label": "vrvsnd:%s:%d:%d:%d:%d:%d:%d" % [sound, volume, rng, interval, jitter, pitch, near],
		"error": "",
	}


static func valid_asset_profile(value: Variant) -> bool:
	return ProjectPaths.valid_profile_value(value)


static func resolve_asset_profile_path(base_file: String, value: String) -> String:
	return ProjectPaths.resolve_asset_profile(base_file, value)


static func valid_mod_profile_id(value: Variant) -> bool:
	if not (value is String):
		return false
	var id := String(value).strip_edges()
	if id.is_empty():
		return false
	var re := RegEx.new()
	re.compile("^[a-z0-9][a-z0-9._:-]{0,63}$")
	return re.search(id) != null


static func valid_mission_profile_id(value: Variant) -> bool:
	return value is String and String(value).strip_edges().to_lower() in MissionProfiles.MISSION_MODES


static func valid_engine_profile_id(value: Variant) -> bool:
	return value is String and ModRegistry.ENGINE_PROFILES.has(String(value).strip_edges())


func read_target_profile(saved_target: Variant) -> bool:
	if not (saved_target is Dictionary):
		return fail("Invalid project target profile metadata.")
	var eng: Variant = saved_target.get("engineProfile", "bzcc-2.0.185")
	var mod: Variant = saved_target.get("modProfile", "stock")
	var mis: Variant = saved_target.get("missionProfile", "blank")
	if not valid_engine_profile_id(eng) or not valid_mod_profile_id(mod) or not valid_mission_profile_id(mis):
		return fail("Invalid project target profile identifiers.")
	engine_profile = String(eng).strip_edges()
	mod_profile = String(mod).strip_edges().to_lower()
	mission_profile = String(mis).strip_edges().to_lower()
	profile_explicit = bool(saved_target.get("explicit", true))
	return true


func set_target_profile(next_mod: String, next_mission: String, next_engine: String = "") -> bool:
	if not _admit_document_mutation("switching target profiles"):
		return false
	var mod_clean := next_mod.strip_edges().to_lower()
	var mis_clean := next_mission.strip_edges().to_lower()
	var eng_clean := next_engine.strip_edges() if not next_engine.strip_edges().is_empty() else engine_profile
	if not valid_mod_profile_id(mod_clean):
		return fail("Invalid target mod profile identifier.")
	if not valid_mission_profile_id(mis_clean):
		return fail("Invalid target mission profile identifier.")
	if not valid_engine_profile_id(eng_clean):
		return fail("Invalid target engine profile identifier.")
	var before := {"engine": engine_profile, "mod": mod_profile, "mission": mission_profile, "explicit": profile_explicit}
	var after := {"engine": eng_clean, "mod": mod_clean, "mission": mis_clean, "explicit": true}
	if before == after:
		return true
	push_history({"target_profile": true, "before": before, "after": after})
	_apply_target_profile(after)
	return true


func _apply_target_profile(state: Dictionary) -> void:
	engine_profile = String(state["engine"])
	mod_profile = String(state["mod"])
	mission_profile = String(state["mission"])
	profile_explicit = bool(state["explicit"])
	profile_changed.emit()


static func valid_mission_dll_name(value: Variant) -> bool:
	return BznObjects.valid_mission_dll_name(value)


func effective_mission_dll() -> String:
	if has_mission_dll_override:
		return mission_dll_override
	return String(package.mission_dll) if package != null else ""


func has_mission_dll_edit() -> bool:
	return has_mission_dll_override and mission_dll_override != (String(package.mission_dll) if package != null else "")


func set_mission_dll(next_dll: String) -> bool:
	if not _admit_document_mutation("changing the mission DLL"):
		return false
	if not valid_mission_dll_name(next_dll):
		return fail("Invalid mission DLL filename (expected empty or *.dll).")
	var clean := next_dll.strip_edges()
	var before := {"has": has_mission_dll_override, "dll": mission_dll_override}
	var base_dll := String(package.mission_dll) if package != null else ""
	var after := {"has": clean != base_dll, "dll": clean if clean != base_dll else ""}
	if before == after:
		return true
	push_history({"mission_dll": true, "before": before, "after": after})
	_apply_mission_dll(after)
	return true


func _apply_mission_dll(state: Dictionary) -> void:
	has_mission_dll_override = bool(state.get("has", false))
	mission_dll_override = String(state.get("dll", ""))
	profile_changed.emit()


func has_readable_environment() -> bool:
	return package != null and not package.sky_name.is_empty() and bool(package.sky_env.get("readable", false))


func can_edit_environment() -> bool:
	return package != null and not package.sky_name.is_empty() and SkyEnv.is_writable(package.sky_env)


func has_environment_edits() -> bool:
	return not environment_edits.is_empty()


func effective_environment() -> Dictionary:
	if not has_readable_environment():
		return {}
	var base: Dictionary = (package.sky_env.get("fields", {}) as Dictionary).duplicate(true)
	for k: String in environment_edits:
		base[k] = environment_edits[k].duplicate(true) if environment_edits[k] is Array else environment_edits[k]
	return base


func set_environment_edits(next_edits: Dictionary) -> bool:
	if not _admit_document_mutation("changing environment settings"):
		return false
	if not can_edit_environment():
		var reason := String(package.sky_env.get("writeRefusalReason", "")) if package != null else ""
		if reason.is_empty() and package != null:
			reason = String(package.sky_env.get("error", ""))
		if reason.is_empty():
			reason = "This map does not have a verified writable native .SKY layout."
		return fail(reason)
	var base_fields: Dictionary = package.sky_env.get("fields", {})
	var err := SkyEnv.validate_edits(next_edits, base_fields)
	if not err.is_empty():
		return fail(err)
	var pruned := {}
	for k: String in next_edits:
		var val: Variant = next_edits[k]
		var base_val: Variant = base_fields.get(k, null)
		if val is Array and base_val is Array and (val as Array).size() == 4 and (base_val as Array).size() == 4:
			var same := true
			for i in 4:
				if absf(float(val[i]) - float(base_val[i])) > 0.0005:
					same = false
					break
			if not same:
				pruned[k] = [float(val[0]), float(val[1]), float(val[2]), float(val[3])]
		elif (val is float or val is int) and (base_val is float or base_val is int):
			if absf(float(val) - float(base_val)) > 0.0005:
				pruned[k] = float(val)
	var before := environment_edits.duplicate(true)
	if before == pruned:
		return true
	push_history({"environment": true, "before": before, "after": pruned.duplicate(true)})
	_apply_environment_edits(pruned)
	return true


func _apply_environment_edits(state: Dictionary) -> void:
	environment_edits = state.duplicate(true)
	environment_changed.emit()


func has_tile_texture_edits() -> bool:
	return not tile_texture_edits.is_empty()


func base_tile_texture(slot: int) -> String:
	if package == null or slot < 0 or slot >= 16:
		return ""
	var tex_sec: Dictionary = package.metadata.get("trn", {}).get("texture", {})
	return String(tex_sec.get("tiletexture%d" % slot, "")).strip_edges().trim_prefix('"').trim_suffix('"')


func effective_tile_texture(slot: int) -> String:
	if slot < 0 or slot >= 16:
		return ""
	if tile_texture_edits.has(slot):
		return String(tile_texture_edits[slot])
	return base_tile_texture(slot)


func effective_tile_textures_dict() -> Dictionary:
	var out := {}
	if package != null:
		var base_sec: Dictionary = package.metadata.get("trn", {}).get("texture", {})
		for k: String in base_sec:
			out[k] = base_sec[k]
	for slot: int in tile_texture_edits:
		var val := String(tile_texture_edits[slot])
		var key := "tiletexture%d" % slot
		if val.is_empty():
			out.erase(key)
		else:
			out[key] = '"%s"' % val
	return out


func set_tile_texture_slot(slot: int, filename: String) -> bool:
	if package == null or slot < 0 or slot >= 16:
		return fail("Tile texture slot must be between 0 and 15.")
	if not _admit_document_mutation("changing terrain tile texture slot"):
		return false
	var clean := filename.strip_edges().trim_prefix('"').trim_suffix('"')
	if not valid_tile_texture_name(clean):
		return fail("Tile texture filename must be a plain filename without path separators or quotes.")
	var before := tile_texture_edits.duplicate(true)
	var after := tile_texture_edits.duplicate(true)
	var orig := base_tile_texture(slot)
	if clean == orig:
		after.erase(slot)
	else:
		after[slot] = clean
	if before == after:
		return true
	push_history({"tile_textures": true, "before": before, "after": after.duplicate(true)})
	_apply_tile_texture_edits(after)
	return true


func _apply_tile_texture_edits(state: Dictionary) -> void:
	tile_texture_edits = state.duplicate(true)
	tile_textures_changed.emit()


static func _to_int_array(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		for item in (raw as Array):
			out.append(int(item))
	return out


func ensure_layer_uids() -> void:
	if layers.is_empty():
		layers = [Graph.layer()]
	while layer_uids.size() < layers.size():
		layer_uids.append(next_layer_id)
		next_layer_id += 1
	if layer_uids.size() > layers.size():
		layer_uids.resize(layers.size())


func layer_uid(index: int) -> int:
	ensure_layer_uids()
	if index < 0 or index >= layer_uids.size():
		return -1
	return layer_uids[index]


func layer_index_by_uid(uid: int) -> int:
	ensure_layer_uids()
	return layer_uids.find(uid)


func _normalized_layer_stack(raw_layers: Array) -> Array:
	var result: Array = []
	for item in raw_layers:
		result.append(Graph.normalize_layer(item as Dictionary))
	return result


func commit_procedural_layers(next_layers: Array, next_uids: Array[int] = [], focus_index: int = -1, clear_active_preview: bool = true) -> bool:
	if package == null:
		return fail("Open a map before editing procedural layers.")
	if has_active_edit_gesture():
		return fail("Finish the current edit gesture before editing procedural layers.")
	if next_layers.is_empty() or next_layers.size() > Graph.MAX_LAYERS:
		return fail("A node stack needs one to %d layers." % Graph.MAX_LAYERS)
	var graph := Graph.new()
	if not graph.validate_stack(next_layers):
		return fail(graph.error)
	ensure_layer_uids()
	var before_layers := _normalized_layer_stack(layers)
	var before_uids: Array[int] = layer_uids.duplicate()
	var before_next_uid: int = next_layer_id
	var local_next_uid: int = before_next_uid
	for uid in before_uids:
		local_next_uid = maxi(local_next_uid, uid + 1)
	var after_layers := _normalized_layer_stack(next_layers)
	var after_uids: Array[int] = []
	if next_uids.size() == after_layers.size():
		var seen := {}
		for uid in next_uids:
			var clean_uid := int(uid)
			if clean_uid <= 0 or seen.has(clean_uid):
				clean_uid = local_next_uid
				local_next_uid += 1
			seen[clean_uid] = true
			after_uids.append(clean_uid)
			local_next_uid = maxi(local_next_uid, clean_uid + 1)
	else:
		for i in after_layers.size():
			if i < before_uids.size():
				after_uids.append(before_uids[i])
			else:
				after_uids.append(local_next_uid)
				local_next_uid += 1
	if before_layers == after_layers and before_uids == after_uids:
		next_layer_id = local_next_uid
		return true
	if clear_active_preview and has_preview():
		clear_preview()
	var focus_before := clampi(focus_index if focus_index >= 0 else 0, 0, maxi(0, before_layers.size() - 1))
	var focus_after := clampi(focus_index if focus_index >= 0 else 0, 0, maxi(0, after_layers.size() - 1))
	push_history({
		"layers": true,
		"before": before_layers.duplicate(true),
		"after": after_layers.duplicate(true),
		"uids_before": before_uids.duplicate(),
		"uids_after": after_uids.duplicate(),
		"next_uid_before": before_next_uid,
		"next_uid_after": local_next_uid,
		"focus_before": focus_before,
		"focus_after": focus_after,
	})
	next_layer_id = local_next_uid
	_apply_procedural_layers(after_layers, after_uids, focus_after)
	return true


func add_procedural_layer(template_layer: Dictionary = {}) -> int:
	if package == null:
		fail("Open a map before adding procedural layers.")
		return -1
	ensure_layer_uids()
	if layers.size() >= Graph.MAX_LAYERS:
		fail("Maximum procedural layer count (%d) reached." % Graph.MAX_LAYERS)
		return -1
	var item := Graph.normalize_layer(template_layer) if not template_layer.is_empty() else Graph.layer()
	var staged := _normalized_layer_stack(layers)
	staged.append(item)
	var staged_uids: Array[int] = layer_uids.duplicate()
	var new_uid := next_layer_id
	staged_uids.append(new_uid)
	var target_idx := staged.size() - 1
	if not commit_procedural_layers(staged, staged_uids, target_idx):
		return -1
	return target_idx


func remove_procedural_layer(index: int) -> bool:
	if package == null:
		return fail("Open a map before removing procedural layers.")
	ensure_layer_uids()
	if index < 0 or index >= layers.size():
		return fail("Invalid procedural layer index.")
	if layers.size() <= 1:
		return fail("At least one procedural layer must remain.")
	var staged := _normalized_layer_stack(layers)
	var staged_uids: Array[int] = layer_uids.duplicate()
	staged.remove_at(index)
	staged_uids.remove_at(index)
	var next_focus := mini(index, staged.size() - 1)
	return commit_procedural_layers(staged, staged_uids, next_focus)


func move_procedural_layer(index: int, target: int) -> bool:
	if package == null:
		return fail("Open a map before reordering procedural layers.")
	ensure_layer_uids()
	if index < 0 or index >= layers.size() or target < 0 or target >= layers.size():
		return fail("Invalid procedural layer index.")
	if index == target:
		return true
	var staged := _normalized_layer_stack(layers)
	var staged_uids: Array[int] = layer_uids.duplicate()
	var moved_layer: Dictionary = staged.pop_at(index)
	var moved_uid: int = staged_uids.pop_at(index)
	staged.insert(target, moved_layer)
	staged_uids.insert(target, moved_uid)
	return commit_procedural_layers(staged, staged_uids, target)


func set_procedural_layer_enabled(index: int, enabled: bool) -> bool:
	if package == null:
		return fail("Open a map before editing procedural layers.")
	ensure_layer_uids()
	if index < 0 or index >= layers.size():
		return fail("Invalid procedural layer index.")
	var staged := _normalized_layer_stack(layers)
	if bool(staged[index].get("enabled", true)) == enabled:
		return true
	staged[index]["enabled"] = enabled
	return commit_procedural_layers(staged, layer_uids.duplicate(), index)


func set_procedural_layer_opacity(index: int, value: float) -> bool:
	if package == null:
		return fail("Open a map before editing procedural layers.")
	ensure_layer_uids()
	if index < 0 or index >= layers.size():
		return fail("Invalid procedural layer index.")
	if not is_finite(value) or value < 0.0 or value > 1.0:
		return fail("Layer opacity must be between 0.0 and 1.0.")
	var staged := _normalized_layer_stack(layers)
	if is_equal_approx(float(staged[index].get("opacity", 1.0)), value):
		return true
	staged[index]["opacity"] = value
	return commit_procedural_layers(staged, layer_uids.duplicate(), index)


func replace_procedural_layers(staged_stack: Array, focus_index: int = -1, staged_uids: Array[int] = []) -> bool:
	return commit_procedural_layers(staged_stack, staged_uids, focus_index)


func _apply_procedural_layers(state_layers: Array, state_uids: Array[int], focus_index: int = -1) -> void:
	layers = _normalized_layer_stack(state_layers)
	layer_uids = state_uids.duplicate()
	ensure_layer_uids()
	layer_stack_revision += 1
	var sel := clampi(focus_index, 0, maxi(0, layers.size() - 1)) if focus_index >= 0 else -1
	layers_changed.emit(sel)


# --- Non-destructive color layers --------------------------------------------

func _color_snapshot() -> Array:
	var out: Array = []
	for item in color_layers:
		out.append(ColorLayers.normalize(item as Dictionary))
	return out


func _apply_color_layers(state: Array, active_uid: int) -> void:
	color_layers = []
	for item in state:
		color_layers.append(ColorLayers.normalize(item as Dictionary))
	active_color_uid = active_uid
	if active_color_uid < 0 and not color_layers.is_empty():
		active_color_uid = int((color_layers[0] as Dictionary)["uid"])
	# A solo whose layer disappeared (delete/undo/redo) must not leave the
	# preview stack empty while the panel shows no solo checkbox.
	if color_solo_uid != 0 and color_index_by_uid(color_solo_uid) < 0:
		color_solo_uid = 0
	color_revision += 1
	color_layers_changed.emit(active_color_uid)


func _commit_color_layers(state: Array, active_uid: int, next_uid_after: int = -1) -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before editing color layers.")
	if not ColorLayers.validate_stack(state, package.terrain.heights.size()):
		return fail("Invalid color layer stack.")
	var before := _color_snapshot()
	var after: Array = []
	for item in state:
		after.append(ColorLayers.normalize(item as Dictionary))
	if before == after and active_color_uid == active_uid:
		return true
	var gray_active := _grayscale_mask_active
	var color_preview_active := _color_live_preview or _color_composition_active
	if color_preview_active:
		_clear_color_live_preview()
		if _color_composition_active:
			clear_preview()
	var history := {"color": true, "before": before, "after": after,
		"active_before": active_color_uid, "active_after": active_uid}
	if next_uid_after >= 0:
		history["next_uid_before"] = next_color_uid
		history["next_uid_after"] = next_uid_after
	push_history(history)
	_apply_color_layers(after, active_uid)
	if gray_active:
		_refresh_grayscale_after_mutation()
	elif color_preview_active:
		color_preview()
	return true


## NS23 Wave D: duplicate a layer's display name within the domain's length
## limit. The copy stays a distinct, printable-ASCII name when the source name
## was valid.
func _duplicate_layer_name(base: String, max_length: int) -> String:
	var clean := base.strip_edges()
	if clean.is_empty():
		clean = "Layer"
	var suffix := " copy"
	if clean.length() + suffix.length() <= max_length:
		return clean + suffix
	return clean.substr(0, maxi(1, max_length - suffix.length())) + suffix


func add_color_layer() -> int:
	if package == null or color_layers.size() >= ColorLayers.MAX_LAYERS or has_active_edit_transaction():
		return -1
	var state := _color_snapshot()
	var uid := next_color_uid
	state.append(ColorLayers.layer(uid))
	if not _commit_color_layers(state, uid, uid + 1):
		return -1
	next_color_uid += 1
	return color_layers.size() - 1


func remove_color_layer(index: int) -> bool:
	if index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var state := _color_snapshot()
	var removed_uid := int((state[index] as Dictionary)["uid"])
	state.remove_at(index)
	var next_uid := active_color_uid
	if removed_uid == next_uid:
		next_uid = -1 if state.is_empty() else int((state[mini(index, state.size() - 1)] as Dictionary)["uid"])
	return _commit_color_layers(state, next_uid)


## NS23 Wave D: duplicate a color layer with its content, mask and settings.
## One undo step; the copy gets a fresh stable UID and becomes active.
func duplicate_color_layer(index: int) -> int:
	if package == null or index < 0 or index >= color_layers.size():
		fail("Invalid color layer index.")
		return -1
	if color_layers.size() >= ColorLayers.MAX_LAYERS:
		fail("Too many color layers (max %d)." % ColorLayers.MAX_LAYERS)
		return -1
	if has_active_edit_transaction():
		fail("Finish the active edit before duplicating color layers.")
		return -1
	var state := _color_snapshot()
	var uid := next_color_uid
	var copy: Dictionary = ColorLayers.normalize(state[index] as Dictionary)
	copy["uid"] = uid
	copy["name"] = _duplicate_layer_name(String(copy.get("name", "Color")), ColorLayers.MAX_NAME_LENGTH)
	state.insert(index + 1, copy)
	if not _commit_color_layers(state, uid, uid + 1):
		return -1
	next_color_uid = uid + 1
	return index + 1


func set_color_layer_enabled(index: int, enabled: bool) -> bool:
	if index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var state := _color_snapshot()
	if bool((state[index] as Dictionary)["enabled"]) == enabled:
		return true
	(state[index] as Dictionary)["enabled"] = enabled
	return _commit_color_layers(state, active_color_uid)


## Color masks are sparse per-sample strength multipliers stored on the color
## layer. No mask means strength 1. A mask has an explicit default plus sparse
## overrides, so a missing key never ambiguously means 0 or 1.
func add_color_mask(index: int, default_strength: float = 0.0) -> bool:
	if package == null or index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	if (color_layers[index] as Dictionary).get("mask", null) != null:
		return fail("Color layer already has a mask.")
	if not is_finite(default_strength) or default_strength < 0.0 or default_strength > 1.0:
		return fail("Invalid color mask default strength.")
	var state := _color_snapshot()
	(state[index] as Dictionary)["mask"] = ColorLayers.mask(default_strength)
	return _commit_color_layers(state, active_color_uid)


func remove_color_mask(index: int) -> bool:
	if package == null or index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var state := _color_snapshot()
	if (state[index] as Dictionary).get("mask", null) == null:
		return true
	(state[index] as Dictionary)["mask"] = null
	return _commit_color_layers(state, active_color_uid)


func set_color_mask_enabled(index: int, enabled: bool) -> bool:
	if package == null or index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var state := _color_snapshot()
	var mask_data: Variant = (state[index] as Dictionary).get("mask", null)
	if not mask_data is Dictionary:
		return fail("Color layer has no mask.")
	if bool((mask_data as Dictionary)["enabled"]) == enabled:
		return true
	(mask_data as Dictionary)["enabled"] = enabled
	return _commit_color_layers(state, active_color_uid)


func set_color_mask_default(index: int, strength: float) -> bool:
	if package == null or index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var state := _color_snapshot()
	var mask_data: Variant = (state[index] as Dictionary).get("mask", null)
	if not mask_data is Dictionary:
		return fail("Color layer has no mask.")
	if not is_finite(strength) or strength < 0.0 or strength > 1.0:
		return fail("Invalid color mask strength.")
	(mask_data as Dictionary)["default"] = strength
	return _commit_color_layers(state, active_color_uid)


## Sparse mask utilities: Fill, Clear and Invert operate on the canonical
## mask record and commit through the existing one-Undo layer lifecycle.
func _mask_op_guard_color(index: int) -> Array:
	if package == null or index < 0 or index >= color_layers.size():
		fail("Invalid color layer index.")
		return []
	if has_active_edit_gesture():
		fail("Finish the current edit gesture before editing a color mask.")
		return []
	var state := _color_snapshot()
	var mask_data: Variant = (state[index] as Dictionary).get("mask", null)
	if not mask_data is Dictionary:
		fail("Color layer has no mask.")
		return []
	return state


func fill_color_mask(index: int, strength: float) -> bool:
	var state := _mask_op_guard_color(index)
	if state.is_empty() or not is_finite(strength) or strength < 0.0 or strength > 1.0:
		return fail("Invalid color mask fill strength.")
	var mask_data: Dictionary = (state[index] as Dictionary)["mask"]
	mask_data["default"] = strength
	mask_data["samples"] = {}
	return _commit_color_layers(state, active_color_uid)


func clear_color_mask_overrides(index: int) -> bool:
	var state := _mask_op_guard_color(index)
	if state.is_empty():
		return false
	var mask_data: Dictionary = (state[index] as Dictionary)["mask"]
	(mask_data["samples"] as Dictionary).clear()
	return _commit_color_layers(state, active_color_uid)


func invert_color_mask(index: int) -> bool:
	var state := _mask_op_guard_color(index)
	if state.is_empty():
		return false
	var mask_data: Dictionary = (state[index] as Dictionary)["mask"]
	var new_default := 1.0 - float(mask_data["default"])
	var inverted: Dictionary = {}
	for key: Variant in (mask_data["samples"] as Dictionary):
		var value := 1.0 - float((mask_data["samples"] as Dictionary)[key])
		if not is_equal_approx(value, new_default):
			inverted[key] = value
	mask_data["default"] = new_default
	mask_data["samples"] = inverted
	return _commit_color_layers(state, active_color_uid)


func begin_color_mask_stroke() -> bool:
	if package == null or has_active_edit_transaction() or has_staged_opacity_gesture():
		return fail("Finish the current edit before painting a color mask.")
	if has_active_preview_context() and preview_owner != "color" and not _color_composition_active \
		and not (_grayscale_mask_active and _grayscale_domain == "color"):
		return fail("Cancel the foreign preview before painting a color mask.")
	var index := color_index_by_uid(active_color_uid)
	if index < 0 or (color_layers[index] as Dictionary).get("mask", null) == null:
		return fail("Select a color layer with a mask.")
	color_mask_stroke_active = true
	_color_mask_before = _color_snapshot()
	_color_mask_uid = active_color_uid
	return true


func color_mask_dab(point: Vector2, radius_m: float, strength: float, shape := BrushShape.BELL, flow := 1.0) -> bool:
	if not color_mask_stroke_active or not is_finite(strength) \
		or strength < 0.0 or strength > 1.0 \
		or not is_finite(flow) or flow < 0.0 or flow > 1.0 \
		or not point.is_finite() or not is_finite(radius_m) \
		or radius_m <= 0.0 or radius_m > 256.0:
		return fail("Invalid color mask dab.")
	var index := color_index_by_uid(_color_mask_uid)
	if index < 0:
		return fail("The masked color layer is no longer available.")
	var terrain := package.terrain
	var region := brush_region(point, radius_m)
	if not region.has_area():
		return true
	var radius := radius_m / terrain.SPACING
	var layer_data: Dictionary = color_layers[index]
	var mask_data: Dictionary = layer_data["mask"]
	var samples: Dictionary = mask_data["samples"]
	var default_value := float(mask_data["default"])
	var journal: Dictionary = {}
	var journal_present: Dictionary = {}
	var changed_indices: Array[int] = []
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var weight := brush_weight(point - Vector2(x, z), radius, shape)
			if weight <= 0.0:
				continue
			var sample_index := z * terrain.dimensions.x + x
			if sample_index < 0 or sample_index >= terrain.heights.size():
				continue
			if not sample_in_mask_selection(x, z):
				continue
			var previous := float(samples.get(sample_index, default_value))
			var was_present := samples.has(sample_index)
			var next := clampf(lerpf(previous, strength, clampf(weight * flow, 0.0, 1.0)), 0.0, 1.0)
			if is_equal_approx(next, default_value):
				if not was_present:
					continue
			elif is_equal_approx(next, previous):
				continue
			if not journal.has(sample_index):
				journal[sample_index] = previous
				journal_present[sample_index] = was_present
			if is_equal_approx(next, default_value):
				samples.erase(sample_index)
			else:
				samples[sample_index] = next
			changed_indices.append(sample_index)
	if changed_indices.is_empty():
		return true
	if not ColorLayers.validate_stack([layer_data], terrain.heights.size()):
		for restore_index: int in journal:
			if bool(journal_present[restore_index]):
				samples[restore_index] = float(journal[restore_index])
			else:
				samples.erase(restore_index)
		return fail("Invalid color mask sample produced by stroke.")
	color_revision += 1
	_update_color_live_preview(changed_indices)
	_refresh_grayscale_indices("color", changed_indices)
	return true


func end_color_mask_stroke() -> bool:
	if not color_mask_stroke_active:
		return false
	var before := _color_mask_before
	var after := _color_snapshot()
	var uid := _color_mask_uid
	var changed := after != before
	color_mask_stroke_active = false
	_color_mask_before = []
	_color_mask_uid = -1
	if not changed:
		_clear_color_live_preview()
		return true
	push_history({"color": true, "before": before, "after": after,
		"active_before": uid, "active_after": active_color_uid})
	_clear_color_live_preview()
	return true


func cancel_color_mask_stroke() -> void:
	if not color_mask_stroke_active:
		return
	var before := _color_mask_before
	var uid := _color_mask_uid
	color_mask_stroke_active = false
	_color_mask_before = []
	_color_mask_uid = -1
	_clear_color_live_preview()
	_apply_color_layers(before, uid)
	if _color_composition_active:
		color_preview()


func begin_color_opacity_preview(index: int) -> bool:
	if package == null or index < 0 or index >= color_layers.size():
		return fail("Invalid color layer opacity gesture.")
	if has_active_edit_transaction() or _color_live_preview:
		return fail("Finish the current stroke before editing color opacity.")
	if has_staged_opacity_gesture():
		return fail("Finish the current opacity gesture first.")
	if has_active_preview_context() and preview_owner != "color":
		return fail("Cancel the foreign preview before editing color opacity.")
	_color_opacity_preview_uid = int((color_layers[index] as Dictionary)["uid"])
	_color_opacity_preview_value = float((color_layers[index] as Dictionary)["opacity"])
	return true


func preview_color_layer_opacity(uid: int, value: float) -> bool:
	if package == null or _color_opacity_preview_uid < 0 or uid != _color_opacity_preview_uid:
		return false
	if stroke_active or color_stroke_active:
		return false
	if not is_finite(value) or value < 0.0 or value > 1.0:
		return false
	if has_active_preview_context() and preview_owner != "color":
		return false
	var index := color_index_by_uid(uid)
	if index < 0:
		return false
	_color_opacity_preview_value = clampf(value, 0.0, 1.0)
	var staged := _color_snapshot()
	(staged[index] as Dictionary)["opacity"] = _color_opacity_preview_value
	var preview := ColorLayers.compose_all(package.terrain, staged, package.terrain.color_edits)
	return show_color_preview(preview)


func cancel_color_opacity_preview(uid: int = -1) -> void:
	if _color_opacity_preview_uid < 0:
		return
	if uid >= 0 and uid != _color_opacity_preview_uid:
		return
	_color_opacity_preview_uid = -1
	_color_opacity_preview_value = NAN
	if _color_composition_active:
		show_color_preview(ColorLayers.compose_all(package.terrain, color_layers, package.terrain.color_edits))


func commit_color_opacity_preview(uid: int, value: float) -> bool:
	if _color_opacity_preview_uid < 0 or uid != _color_opacity_preview_uid:
		return false
	var index := color_index_by_uid(uid)
	var final_value := _color_opacity_preview_value if not is_finite(value) else clampf(value, 0.0, 1.0)
	var had_preview := _color_composition_active
	_color_opacity_preview_uid = -1
	_color_opacity_preview_value = NAN
	if index < 0 or not is_finite(final_value) or final_value < 0.0 or final_value > 1.0:
		if had_preview:
			show_color_preview(ColorLayers.compose_all(package.terrain, color_layers, package.terrain.color_edits))
		return false
	var changed := not is_equal_approx(float((color_layers[index] as Dictionary)["opacity"]), final_value)
	var ok := true
	if changed:
		ok = set_color_layer_opacity(index, final_value)
	if had_preview:
		show_color_preview(ColorLayers.compose_all(package.terrain, color_layers, package.terrain.color_edits))
	return ok


func set_color_layer_opacity(index: int, value: float) -> bool:
	if index < 0 or index >= color_layers.size() or not is_finite(value) or value < 0.0 or value > 1.0:
		return fail("Invalid color layer opacity.")
	var state := _color_snapshot()
	if is_equal_approx(float((state[index] as Dictionary)["opacity"]), value):
		return true
	(state[index] as Dictionary)["opacity"] = value
	return _commit_color_layers(state, active_color_uid)


func rename_color_layer(index: int, name: String) -> bool:
	if index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var state := _color_snapshot()
	var clean := name.strip_edges().substr(0, ColorLayers.MAX_NAME_LENGTH)
	if String((state[index] as Dictionary).get("name", "")) == clean:
		return true
	(state[index] as Dictionary)["name"] = clean
	return _commit_color_layers(state, active_color_uid)


func move_color_layer(from: int, to: int) -> bool:
	if from < 0 or to < 0 or from >= color_layers.size() or to >= color_layers.size() or from == to:
		return false
	var state := _color_snapshot()
	var moved: Dictionary = state[from]
	state.remove_at(from)
	state.insert(clampi(to, 0, state.size()), moved)
	return _commit_color_layers(state, active_color_uid)


func set_active_color_layer(index: int) -> bool:
	if index < 0 or index >= color_layers.size():
		return fail("Invalid color layer index.")
	var uid := int((color_layers[index] as Dictionary)["uid"])
	if uid == active_color_uid:
		return true
	active_color_uid = uid
	color_layers_changed.emit(active_color_uid)
	return true


func color_index_by_uid(uid: int) -> int:
	for i in color_layers.size():
		if int((color_layers[i] as Dictionary)["uid"]) == uid:
			return i
	return -1


## One color stroke = one Undo entry, including every mirror dab. Dabs stage
## RGB words and coverage into the active layer's sparse dictionary; rollback
## restores only touched samples. Native color_edits are never written.
func begin_color_stroke() -> bool:
	if package == null or has_active_edit_transaction() or has_staged_opacity_gesture():
		return fail("Finish the current stroke or opacity gesture before color layer painting.")
	if has_active_preview_context() and preview_owner != "color":
		return fail("Cancel the foreign preview before color layer painting.")
	if color_index_by_uid(active_color_uid) < 0:
		return fail("Create or activate a color layer first.")
	color_stroke_active = true
	_color_stroke_before = _color_snapshot()
	_color_stroke_uid = active_color_uid
	_color_stroke_touched = false
	_color_stroke_sample_value = {}
	_color_stroke_coverage = {}
	return true


func _stage_color_dab(point: Vector2, radius_m: float, value: int, shape: int, pressure: float) -> bool:
	var index_active := color_index_by_uid(active_color_uid)
	if index_active < 0:
		return fail("Create or activate a color layer first.")
	if value < 0 or value > 0xffffff or not is_finite(pressure):
		return true
	var region := brush_region(point, radius_m)
	if not region.has_area():
		return true
	var terrain := package.terrain
	var radius := radius_m / terrain.SPACING
	var p := clampf(pressure, 0.0, 1.0)
	var layer_data: Dictionary = color_layers[index_active]
	var samples: Dictionary = layer_data["samples"]
	var journal: Dictionary = {}
	var changed_indices: Array[int] = []
	var touched := false
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var weight := brush_weight(point - Vector2(x, z), radius, shape)
			if weight <= 0.0:
				continue
			var index := z * terrain.dimensions.x + x
			if index < 0 or index >= terrain.heights.size():
				continue
			var coverage := clampf(weight * p, 0.0, 1.0)
			if coverage <= 0.0:
				continue
			if color_stroke_active and not journal.has(index):
				journal[index] = (samples[index] as Dictionary).duplicate() if samples.has(index) else null
			var old_value: int = int((samples[index] as Dictionary)["rgb"]) if samples.has(index) else -1
			var old_coverage := float((samples[index] as Dictionary)["coverage"]) if samples.has(index) else 0.0
			# Inside one stroke, repeated or mirrored dabs keep the strongest
			# coverage across every dab. A new stroke replaces committed coverage.
			var new_coverage := coverage
			if color_stroke_active and _color_stroke_coverage.has(index):
				new_coverage = maxf(coverage, float(_color_stroke_coverage[index]))
			if old_value == value and is_equal_approx(old_coverage, new_coverage):
				continue
			samples[index] = {"rgb": value, "coverage": new_coverage}
			if color_stroke_active:
				_color_stroke_coverage[index] = new_coverage
			changed_indices.append(index)
			touched = true
	if not touched:
		return true
	if not ColorLayers.validate_stack([layer_data], terrain.heights.size()):
		for index: int in journal:
			if journal[index] != null:
				samples[index] = journal[index]
			else:
				samples.erase(index)
		return fail("Invalid color layer sample produced by stroke.")
	if color_stroke_active:
		for index: int in changed_indices:
			_color_stroke_sample_value[index] = (samples[index] as Dictionary).duplicate()
		color_revision += 1
		_color_stroke_touched = true
		_update_color_live_preview(changed_indices)
	else:
		_apply_color_layers(_color_snapshot(), active_color_uid)
	return true


func _update_color_live_preview(changed_indices: Array[int]) -> void:
	if package == null or not (color_stroke_active or color_mask_stroke_active) or changed_indices.is_empty():
		return
	# The gray view already paints the mask samples incrementally; a color
	# composition preview would hijack its ownership for no visual gain.
	if _grayscale_mask_active and _grayscale_domain == "color":
		return
	if not _color_live_preview:
		_color_live_preview = true
		preview_owner = "color"
		preview_source_revision = document_id_source_revision()
	var terrain := package.terrain
	var existing: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	var preview := existing.duplicate()
	var repaint: Dictionary = {}
	for index: int in changed_indices:
		if index < 0 or index >= terrain.heights.size():
			continue
		var word := ColorLayers.compose_word(terrain.source_material_value(Terrain.Layer.COLOR, index),
			terrain.color_edits, color_layers, index)
		if word == terrain.committed_material_value(Terrain.Layer.COLOR, index):
			preview.erase(index)
		else:
			preview[index] = word
		repaint[index] = preview.get(index, terrain.committed_material_value(Terrain.Layer.COLOR, index))
	show_color_preview(preview, repaint)


## A Color preview is allowed only when no live stroke or foreign-tool context
## owns the document. An empty composition still owns the preview, so admission
## checks the semantic context instead of the presence of changed samples.
func _admit_color_preview() -> bool:
	if package == null or stroke_active:
		return false
	if color_stroke_active or _color_live_preview:
		return true
	if _sculpt_opacity_preview_uid >= 0 and _color_opacity_preview_uid < 0:
		return false
	return not has_active_preview_context() or preview_owner == "color"


func show_color_preview(values: Dictionary, repaint: Dictionary = {}) -> bool:
	if not _admit_color_preview():
		return fail("Cancel the active stroke or foreign preview before showing color composition.")
	if not valid_preview({}, {Terrain.Layer.COLOR: values}):
		return fail("Invalid color preview.")
	var terrain := package.terrain
	var previous: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	var changes := {}
	for index: int in values:
		if values[index] != terrain.committed_material_value(Terrain.Layer.COLOR, index):
			changes[index] = values[index]
	if changes.is_empty():
		terrain.material_previews.erase(Terrain.Layer.COLOR)
	else:
		terrain.material_previews[Terrain.Layer.COLOR] = changes
	preview_owner = "color"
	preview_source_revision = document_id_source_revision()
	_color_composition_active = true
	var dirty := repaint.duplicate()
	if dirty.is_empty():
		dirty = previous.duplicate()
		for index: int in changes:
			dirty[index] = changes[index]
	for index: int in dirty:
		if not changes.has(index) and not previous.has(index):
			continue
		dirty[index] = changes.get(index, terrain.committed_material_value(Terrain.Layer.COLOR, index))
	refresh_materials(Terrain.Layer.COLOR, dirty)
	return true


func color_preview() -> bool:
	if package == null or color_layers.is_empty():
		return fail("Create a color layer before previewing.")
	var edits := ColorLayers.compose_all(package.terrain, _color_solo_stack(), package.terrain.color_edits)
	return show_color_preview(edits)


func _clear_color_live_preview() -> void:
	if not _color_live_preview:
		return
	_color_live_preview = false
	_color_composition_active = false
	preview_owner = ""
	preview_source_revision = ""
	var terrain := package.terrain
	var previous: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	terrain.material_previews.erase(Terrain.Layer.COLOR)
	refresh_materials(Terrain.Layer.COLOR, previous)
	if not color_layers.is_empty():
		color_preview()


func end_color_stroke() -> bool:
	if not color_stroke_active:
		return false
	var before := _color_stroke_before
	var uid := _color_stroke_uid
	var after := _color_snapshot()
	var changed := _color_stroke_touched and after != before
	color_stroke_active = false
	_color_stroke_before = []
	_color_stroke_uid = -1
	_color_stroke_touched = false
	_color_stroke_sample_value = {}
	_color_stroke_coverage = {}
	_clear_color_live_preview()
	if not changed:
		return true
	push_history({"color": true, "before": before, "after": after,
		"active_before": uid, "active_after": active_color_uid})
	return true


func cancel_color_stroke() -> void:
	if not color_stroke_active:
		return
	var before := _color_stroke_before
	var uid := _color_stroke_uid
	color_stroke_active = false
	_color_stroke_before = []
	_color_stroke_uid = -1
	_color_stroke_touched = false
	_color_stroke_sample_value = {}
	_color_stroke_coverage = {}
	_clear_color_live_preview()
	_apply_color_layers(before, uid)


func color_dab(point: Vector2, radius_m: float, value: int, shape := BrushShape.BELL, pressure := 1.0) -> bool:
	if package == null or stroke_active or (has_preview() and not _color_live_preview and preview_owner != "color"):
		return fail("Finish the current stroke and cancel previews before color layer painting.")
	if color_stroke_active:
		return _stage_color_dab(point, radius_m, value, shape, pressure)
	if not begin_color_stroke():
		return false
	if not _stage_color_dab(point, radius_m, value, shape, pressure):
		cancel_color_stroke()
		return false
	return end_color_stroke()


## Final RGB words for native export: committed native edits composited with
## every enabled color layer and enabled shader layer Tier B OutputColor. Export
## staging uses this without mutating Terrain.color_edits.
func export_colors() -> Dictionary:
	if package == null:
		return {}
	var composed := ColorLayers.compose_all(package.terrain, color_layers, package.terrain.color_edits)
	var shader_out := _compose_shader_layers()
	var s_colors: Dictionary = shader_out.get("colors", {})
	for idx_v in s_colors:
		composed[int(idx_v)] = int(s_colors[idx_v])
	return composed


## Final block tile words for native export: committed tile edits overlaid with
## enabled shader layer Tier B OutputTile results.
func export_tiles() -> Dictionary:
	if package == null:
		return {}
	var composed := package.terrain.tile_edits.duplicate()
	var shader_out := _compose_shader_layers()
	var s_tiles: Dictionary = shader_out.get("tiles", {})
	for block_v in s_tiles:
		composed[int(block_v)] = int(s_tiles[block_v])
	return composed


# --- Non-destructive sculpt layers -------------------------------------------

func _sculpt_snapshot() -> Array:
	var out: Array = []
	for item in sculpt_layers:
		out.append(Sculpt.normalize(item as Dictionary))
	return out


func _apply_sculpt_layers(state: Array, active_uid: int) -> void:
	sculpt_layers = []
	for item in state:
		sculpt_layers.append(Sculpt.normalize(item as Dictionary))
	active_sculpt_uid = active_uid
	if active_sculpt_uid < 0 and not sculpt_layers.is_empty():
		active_sculpt_uid = int((sculpt_layers[0] as Dictionary)["uid"])
	if sculpt_solo_uid != 0 and sculpt_index_by_uid(sculpt_solo_uid) < 0:
		sculpt_solo_uid = 0
	sculpt_revision += 1
	sculpt_layers_changed.emit(active_sculpt_uid)


func _commit_sculpt_layers(state: Array, active_uid: int, next_uid_after: int = -1) -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before editing sculpt layers.")
	if not Sculpt.validate_stack(state, package.terrain.heights.size()):
		return fail("Invalid sculpt layer stack.")
	var before := _sculpt_snapshot()
	var after: Array = []
	for item in state:
		after.append(Sculpt.normalize(item as Dictionary))
	if before == after and active_sculpt_uid == active_uid:
		return true
	# A validated layer mutation invalidates the old composite. Clear only a
	# sculpt-owned preview, then recompose from the new stack; a foreign tool's
	# preview must stay untouched and must not be silently replaced.
	var gray_active := _grayscale_mask_active
	var sculpt_preview_active := (has_preview() and preview_owner == "sculpt") or _sculpt_composition_active
	if sculpt_preview_active:
		clear_preview()
	var history := {"sculpt": true, "before": before, "after": after,
		"active_before": active_sculpt_uid, "active_after": active_uid}
	if next_uid_after >= 0:
		history["next_uid_before"] = next_sculpt_uid
		history["next_uid_after"] = next_uid_after
	push_history(history)
	_apply_sculpt_layers(after, active_uid)
	if gray_active:
		_refresh_grayscale_after_mutation()
	elif sculpt_preview_active:
		# An empty recompose is still an active sculpt composition (e.g. a
		# zero default mask). Keep ownership so the next mutation recomposes.
		_sculpt_composition_active = true
		sculpt_preview()
	return true


func add_sculpt_layer() -> int:
	if package == null or sculpt_layers.size() >= Sculpt.MAX_LAYERS:
		return -1
	var state := _sculpt_snapshot()
	var uid := next_sculpt_uid
	state.append(Sculpt.layer(uid))
	if not _commit_sculpt_layers(state, uid, uid + 1):
		return -1
	next_sculpt_uid = uid + 1
	return sculpt_layers.size() - 1


func remove_sculpt_layer(index: int) -> bool:
	if index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var state := _sculpt_snapshot()
	var removed_uid := int((state[index] as Dictionary)["uid"])
	state.remove_at(index)
	var next_uid := active_sculpt_uid
	if removed_uid == next_uid:
		next_uid = -1 if state.is_empty() else int((state[mini(index, state.size() - 1)] as Dictionary)["uid"])
	return _commit_sculpt_layers(state, next_uid)


## NS23 Wave D: duplicate a sculpt layer with its deltas, mask and settings.
## One undo step; the copy gets a fresh stable UID and becomes active.
func duplicate_sculpt_layer(index: int) -> int:
	if package == null or index < 0 or index >= sculpt_layers.size():
		fail("Invalid sculpt layer index.")
		return -1
	if sculpt_layers.size() >= Sculpt.MAX_LAYERS:
		fail("Too many sculpt layers (max %d)." % Sculpt.MAX_LAYERS)
		return -1
	if has_active_edit_gesture():
		fail("Finish the current edit gesture before duplicating sculpt layers.")
		return -1
	var state := _sculpt_snapshot()
	var uid := next_sculpt_uid
	var copy: Dictionary = Sculpt.normalize(state[index] as Dictionary)
	copy["uid"] = uid
	copy["name"] = _duplicate_layer_name(String(copy.get("name", "Sculpt")), 64)
	state.insert(index + 1, copy)
	if not _commit_sculpt_layers(state, uid, uid + 1):
		return -1
	next_sculpt_uid = uid + 1
	return index + 1


func set_sculpt_layer_enabled(index: int, enabled: bool) -> bool:
	if index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var state := _sculpt_snapshot()
	if bool((state[index] as Dictionary)["enabled"]) == enabled:
		return true
	(state[index] as Dictionary)["enabled"] = enabled
	return _commit_sculpt_layers(state, active_sculpt_uid)


## Opacity gestures stage the displayed value only. The committed layer, its
## Undo history and the composed preview are untouched until commit; each
## preview recomputes from the same composer Native Export uses.
func begin_sculpt_opacity_preview(index: int) -> bool:
	if package == null or index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer opacity gesture.")
	if has_active_edit_transaction():
		return fail("Finish the current stroke before editing sculpt opacity.")
	# Reentrant BEGIN would replace the staged identity and value of the gesture
	# the slider already owns; the Color domain enforces the same contract.
	if has_staged_opacity_gesture():
		return fail("Finish the current opacity gesture first.")
	if has_active_preview_context() and preview_owner != "sculpt":
		return fail("Cancel the foreign preview before editing sculpt opacity.")
	_sculpt_opacity_preview_uid = int((sculpt_layers[index] as Dictionary)["uid"])
	_sculpt_opacity_preview_value = float((sculpt_layers[index] as Dictionary)["opacity"])
	_sculpt_opacity_restore_preview = has_preview() and preview_owner == "sculpt"
	return true


func preview_sculpt_layer_opacity(uid: int, value: float) -> bool:
	if package == null or _sculpt_opacity_preview_uid < 0 or uid != _sculpt_opacity_preview_uid:
		return false
	if has_active_edit_transaction():
		return false
	if not is_finite(value) or value < 0.0 or value > 1.0:
		return false
	var index := sculpt_index_by_uid(uid)
	if index < 0:
		return false
	if has_active_preview_context() and preview_owner != "sculpt":
		return false
	_sculpt_opacity_preview_value = clampf(value, 0.0, 1.0)
	var staged := _sculpt_snapshot()
	(staged[index] as Dictionary)["opacity"] = _sculpt_opacity_preview_value
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var values := Sculpt.compose(base_heights, staged, limit, edits)
	if values.is_empty():
		if has_preview():
			clear_preview()
		return true
	return show_preview(values, {}, "sculpt")


func cancel_sculpt_opacity_preview(uid: int = -1) -> void:
	if _sculpt_opacity_preview_uid < 0:
		return
	if uid >= 0 and uid != _sculpt_opacity_preview_uid:
		return
	_sculpt_opacity_preview_uid = -1
	_sculpt_opacity_preview_value = NAN
	var restore := _sculpt_opacity_restore_preview
	_sculpt_opacity_restore_preview = false
	if preview_owner == "sculpt" and has_preview():
		clear_preview()
	if restore:
		sculpt_preview()


func commit_sculpt_opacity_preview(uid: int, value: float) -> bool:
	if _sculpt_opacity_preview_uid < 0 or uid != _sculpt_opacity_preview_uid:
		return false
	var index := sculpt_index_by_uid(uid)
	var final_value := _sculpt_opacity_preview_value if not is_finite(value) else clampf(value, 0.0, 1.0)
	var had_preview := has_preview() and preview_owner == "sculpt"
	_sculpt_opacity_preview_uid = -1
	_sculpt_opacity_preview_value = NAN
	_sculpt_opacity_restore_preview = false
	if had_preview:
		clear_preview()
	if index < 0 or not is_finite(final_value) or final_value < 0.0 or final_value > 1.0:
		return false
	var changed := not is_equal_approx(float((sculpt_layers[index] as Dictionary)["opacity"]), final_value)
	var ok := true
	if changed:
		ok = set_sculpt_layer_opacity(index, final_value)
	if ok and had_preview:
		sculpt_preview()
	return ok


func set_sculpt_layer_opacity(index: int, value: float) -> bool:
	if index < 0 or index >= sculpt_layers.size() or not is_finite(value) or value < 0.0 or value > 1.0:
		return fail("Invalid sculpt layer opacity.")
	var state := _sculpt_snapshot()
	if is_equal_approx(float((state[index] as Dictionary)["opacity"]), value):
		return true
	(state[index] as Dictionary)["opacity"] = value
	return _commit_sculpt_layers(state, active_sculpt_uid)


func rename_sculpt_layer(index: int, name: String) -> bool:
	if index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var state := _sculpt_snapshot()
	var clean := name.strip_edges().substr(0, 64)
	if String((state[index] as Dictionary).get("name", "")) == clean:
		return true
	(state[index] as Dictionary)["name"] = clean
	return _commit_sculpt_layers(state, active_sculpt_uid)


func move_sculpt_layer(from: int, to: int) -> bool:
	if from < 0 or to < 0 or from >= sculpt_layers.size() or to >= sculpt_layers.size() or from == to:
		return false
	var state := _sculpt_snapshot()
	var moved: Dictionary = state[from]
	state.remove_at(from)
	state.insert(clampi(to, 0, state.size()), moved)
	return _commit_sculpt_layers(state, active_sculpt_uid)


## Active sculpt layer is editor selection, not a terrain edit: no history
## entry, no dirty revision, no preview invalidation, no layer-content change.
func set_active_sculpt_layer(index: int) -> bool:
	if index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var uid := int((sculpt_layers[index] as Dictionary)["uid"])
	if uid == active_sculpt_uid:
		return true
	active_sculpt_uid = uid
	sculpt_layers_changed.emit(active_sculpt_uid)
	return true


func sculpt_index_by_uid(uid: int) -> int:
	for i in sculpt_layers.size():
		if int((sculpt_layers[i] as Dictionary)["uid"]) == uid:
			return i
	return -1


## A sculpt stroke groups any number of dabs (including interpolated segments
## and mirrored dabs) into one Undo entry. Dabs accumulate directly in the live
## layer state; only end_sculpt_stroke() records history. Cancel restores the
## snapshot taken at BEGIN and records nothing.
func begin_sculpt_stroke() -> bool:
	if package == null or has_active_edit_transaction() or has_staged_opacity_gesture() \
			or (has_active_preview_context() and preview_owner != "sculpt"):
		return fail("Finish the current stroke and cancel previews before sculpting.")
	if sculpt_index_by_uid(active_sculpt_uid) < 0:
		return fail("Create or activate a sculpt layer first.")
	sculpt_stroke_active = true
	_sculpt_stroke_before = _sculpt_snapshot()
	_sculpt_stroke_uid = active_sculpt_uid
	_sculpt_stroke_touched = false
	return true


func _stage_sculpt_dab(point: Vector2, radius_m: float, amount: float, shape: int) -> bool:
	var index_active := sculpt_index_by_uid(active_sculpt_uid)
	if index_active < 0:
		return fail("Create or activate a sculpt layer first.")
	if not is_finite(amount) or amount == 0.0:
		return true
	var region := brush_region(point, radius_m)
	if not region.has_area():
		return true
	var terrain := package.terrain
	var radius := radius_m / terrain.SPACING
	# Inside a stroke the layer snapshot was already taken at BEGIN, so mutate
	# the canonical live deltas directly. Deep-copying and revalidating the whole
	# stack per dab grows linearly with all layers and is unnecessary here.
	var state: Array = []
	var deltas: Dictionary
	# Rollback covers only samples this dab touches. Copying every prior sample
	# made a small brush grow with the size of a large sparse layer.
	var journal: Dictionary = {}
	var journal_present: Dictionary = {}
	if sculpt_stroke_active:
		deltas = (sculpt_layers[index_active] as Dictionary)["deltas"]
	else:
		state = _sculpt_snapshot()
		deltas = (state[index_active] as Dictionary)["deltas"]
	var changed_indices: Array[int] = []
	var touched := false
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var weight := brush_weight(point - Vector2(x, z), radius, shape)
			if weight <= 0.0:
				continue
			var index := z * terrain.dimensions.x + x
			if index < 0 or index >= terrain.heights.size():
				continue
			if sculpt_stroke_active and not journal.has(index):
				journal[index] = float(deltas.get(index, 0.0))
				journal_present[index] = deltas.has(index)
			var next := float(deltas.get(index, 0.0)) + amount * weight
			next = snappedf(next, package.granularity)
			if absf(next) <= package.granularity * 0.5:
				deltas.erase(index)
			else:
				deltas[index] = next
			changed_indices.append(index)
			touched = true
	if not touched:
		return true
	if sculpt_stroke_active:
		var touched_before := 0
		for index: int in changed_indices:
			var next_value: float = float(deltas.get(index, 0.0))
			if not is_finite(next_value) or absf(next_value) > Sculpt.MAX_ABS_DELTA:
				for restore_index: int in journal:
					if bool(journal_present[restore_index]):
						deltas[restore_index] = float(journal[restore_index])
					else:
						deltas.erase(restore_index)
				return fail("Sculpt delta exceeded the editable range.")
			if float(journal[index]) != next_value or bool(journal_present[index]) != deltas.has(index):
				touched_before += 1
		if touched_before == 0:
			return true
		sculpt_revision += 1
	else:
		if not Sculpt.validate_stack(state, terrain.heights.size()):
			return fail("Sculpt delta exceeded the editable range.")
		_apply_sculpt_layers(state, active_sculpt_uid)
	_sculpt_stroke_touched = true
	_update_sculpt_live_preview(changed_indices)
	return true


## During a stroke the visible surface must track the mouse without creating a
## second Undo entry or changing preview ownership. Compose every active layer
## only over samples this dab touched, then apply just the changed heights.
## preview_before keeps the original committed height for cancel/finish.
func _update_sculpt_live_preview(changed_indices: Array[int]) -> void:
	if package == null or changed_indices.is_empty():
		return
	var live := sculpt_stroke_active or sculpt_mask_stroke_active
	if not live:
		return
	# The gray view already paints the mask samples incrementally; a sculpt
	# composition preview would hijack its ownership for no visual gain.
	if _grayscale_mask_active and _grayscale_domain == "sculpt":
		return
	if not _sculpt_live_preview:
		_sculpt_live_preview = true
		preview_owner = "sculpt"
		preview_source_revision = document_id_source_revision()
		preview_sculpt_revision = sculpt_revision
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var values := Sculpt.compose_canonical(base_heights, sculpt_layers, limit, edits, changed_indices)
	var frame := {}
	for index: int in values:
		var target: float = values[index]
		if not _sculpt_live_base.has(index):
			_sculpt_live_base[index] = float(edits.get(index, base_heights[index]))
		var base := float(_sculpt_live_base[index])
		if is_equal_approx(target, base):
			preview_after.erase(index)
			preview_before.erase(index)
			if package.terrain.heights[index] != base:
				frame[index] = base
			continue
		preview_before[index] = base
		preview_after[index] = target
		if package.terrain.heights[index] != target:
			frame[index] = target
	apply(frame, false)


func _clear_sculpt_live_preview() -> void:
	if not _sculpt_live_preview:
		return
	var previous := preview_before.duplicate()
	_sculpt_live_preview = false
	_sculpt_live_base = {}
	preview_before = {}
	preview_after = {}
	preview_owner = ""
	preview_source_revision = ""
	preview_sculpt_revision = -1
	preview_generation += 1
	apply(previous, false)


func end_sculpt_stroke() -> bool:
	if not sculpt_stroke_active:
		return false
	var before := _sculpt_stroke_before
	var uid := _sculpt_stroke_uid
	var after := _sculpt_snapshot()
	var changed := _sculpt_stroke_touched and after != before
	sculpt_stroke_active = false
	_sculpt_stroke_before = []
	_sculpt_stroke_uid = -1
	_sculpt_stroke_touched = false
	_clear_sculpt_live_preview()
	if not changed:
		return true
	push_history({"sculpt": true, "before": before, "after": after,
		"active_before": uid, "active_after": active_sculpt_uid})
	return true


func cancel_sculpt_stroke() -> void:
	if not sculpt_stroke_active:
		return
	var before := _sculpt_stroke_before
	var uid := _sculpt_stroke_uid
	sculpt_stroke_active = false
	_sculpt_stroke_before = []
	_sculpt_stroke_uid = -1
	_sculpt_stroke_touched = false
	_clear_sculpt_live_preview()
	_apply_sculpt_layers(before, uid)


## Paint one brush dab into the active sculpt layer. Deltas are relative to the
## committed terrain, so enable/disable and opacity remain reversible. Within
## an active stroke, dabs accumulate without creating Undo entries.
func sculpt_dab(point: Vector2, radius_m: float, amount: float, shape := BrushShape.BELL) -> bool:
	if package == null or (has_active_edit_transaction() and not sculpt_stroke_active) or (has_preview() and not _sculpt_live_preview):
		return fail("Finish the current stroke and cancel previews before sculpting.")
	if sculpt_stroke_active:
		return _stage_sculpt_dab(point, radius_m, amount, shape)
	if not begin_sculpt_stroke():
		return false
	if not _stage_sculpt_dab(point, radius_m, amount, shape):
		cancel_sculpt_stroke()
		return false
	return end_sculpt_stroke()


# --- Selected mask clipboard: copy / paste / duplicate ------------------------

static func mask_domain_valid(domain: String) -> bool:
	return domain == "color" or domain == "sculpt"


func _mask_layer_index(domain: String, index: int) -> int:
	if domain == "color":
		return index if index >= 0 and index < color_layers.size() else -1
	if domain == "sculpt":
		return index if index >= 0 and index < sculpt_layers.size() else -1
	return -1


## Read-only Copy: no mutation, no history, no reference kept into the live
## layer stack. The payload carries the domain and terrain shape it came from.
func copy_mask(domain: String, index: int) -> Dictionary:
	if package == null or not mask_domain_valid(domain):
		fail("Open a map before copying a mask.")
		return {}
	if _mask_layer_index(domain, index) < 0:
		fail("Invalid mask layer index.")
		return {}
	var layer_data: Dictionary = (color_layers[index] if domain == "color" else sculpt_layers[index]) as Dictionary
	var mask_data: Variant = layer_data.get("mask", null)
	if not mask_data is Dictionary:
		fail("The selected layer has no mask.")
		return {}
	return MaskClipboard.capture(domain, mask_data as Dictionary, package.terrain.dimensions)


## Paste is one Undo step, or none at all for a no-op. A payload from another
## domain, another terrain shape or with malformed data is refused before any
## layer state is touched. Cross-domain paste stays refused: both domains use
## the same sample addressing, but the semantics are proven separately per
## domain and silent contamination is the worse failure.
func paste_mask(domain: String, index: int, payload: Dictionary) -> bool:
	if package == null or not mask_domain_valid(domain):
		return fail("Open a map before pasting a mask.")
	if has_active_edit_gesture():
		return fail("Finish the current edit gesture before pasting a mask.")
	if has_active_preview_context() and preview_owner != "mask_grayscale" and preview_owner != domain:
		return fail("Cancel the foreign preview before pasting a mask.")
	if _mask_layer_index(domain, index) < 0:
		return fail("Invalid mask layer index.")
	var terrain := package.terrain
	if not MaskClipboard.validate(payload, domain, terrain.dimensions, terrain.heights.size()):
		return fail("The copied mask does not match this layer's domain or terrain.")
	var state: Array = _color_snapshot() if domain == "color" else _sculpt_snapshot()
	var target: Dictionary = state[index]
	var replacement := MaskClipboard.to_mask(payload)
	var existing: Variant = target.get("mask", null)
	if existing is Dictionary and (existing as Dictionary) == replacement:
		return true
	target["mask"] = replacement
	if domain == "color":
		return _commit_color_layers(state, active_color_uid)
	return _commit_sculpt_layers(state, active_sculpt_uid)


## Applying a preset is a whole-mask operation with exactly the clipboard's
## admission, no-op and one-Undo semantics. A selection rectangle is an editor
## constraint and never crops a preset application.
func apply_mask_preset(domain: String, index: int, payload: Dictionary) -> bool:
	return paste_mask(domain, index, payload)


## Duplicate Mask creates an independent layer in the same domain carrying a
## deep copy of the selected mask, so two layers never share one mutable mask
## dictionary. The new layer becomes the active one and the whole operation is
## a single Undo step.
func duplicate_mask_layer(domain: String, index: int) -> int:
	if package == null or not mask_domain_valid(domain):
		fail("Open a map before duplicating a mask.")
		return -1
	if has_active_edit_gesture():
		fail("Finish the current edit gesture before duplicating a mask.")
		return -1
	if _mask_layer_index(domain, index) < 0:
		fail("Invalid mask layer index.")
		return -1
	var payload := copy_mask(domain, index)
	if payload.is_empty():
		return -1
	var color := domain == "color"
	var limit := ColorLayers.MAX_LAYERS if color else Sculpt.MAX_LAYERS
	var state: Array = _color_snapshot() if color else _sculpt_snapshot()
	if state.size() >= limit:
		fail("The layer stack is full.")
		return -1
	var uid := next_color_uid if color else next_sculpt_uid
	var fresh: Dictionary = ColorLayers.layer(uid) if color else Sculpt.layer(uid)
	var source_name := String((state[index] as Dictionary).get("name", "layer"))
	fresh["name"] = (source_name + " mask copy").substr(0, 64)
	fresh["mask"] = MaskClipboard.to_mask(payload)
	state.append(fresh)
	var ok := _commit_color_layers(state, uid, uid + 1) if color else _commit_sculpt_layers(state, uid, uid + 1)
	if not ok:
		return -1
	if color:
		next_color_uid = uid + 1
	else:
		next_sculpt_uid = uid + 1
	return state.size() - 1


# --- Non-destructive sculpt layer masks --------------------------------------

func add_sculpt_mask(index: int, default_strength: float = 0.0) -> bool:
	if package == null or index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	if (sculpt_layers[index] as Dictionary).get("mask", null) != null:
		return fail("Sculpt layer already has a mask.")
	if not is_finite(default_strength) or default_strength < 0.0 or default_strength > 1.0:
		return fail("Invalid sculpt mask default strength.")
	var state := _sculpt_snapshot()
	(state[index] as Dictionary)["mask"] = Sculpt.mask(default_strength)
	return _commit_sculpt_layers(state, active_sculpt_uid)


func remove_sculpt_mask(index: int) -> bool:
	if package == null or index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var state := _sculpt_snapshot()
	if (state[index] as Dictionary).get("mask", null) == null:
		return true
	(state[index] as Dictionary)["mask"] = null
	return _commit_sculpt_layers(state, active_sculpt_uid)


func set_sculpt_mask_enabled(index: int, enabled: bool) -> bool:
	if package == null or index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var state := _sculpt_snapshot()
	var mask_data: Variant = (state[index] as Dictionary).get("mask", null)
	if not mask_data is Dictionary:
		return fail("Sculpt layer has no mask.")
	if bool((mask_data as Dictionary)["enabled"]) == enabled:
		return true
	(mask_data as Dictionary)["enabled"] = enabled
	return _commit_sculpt_layers(state, active_sculpt_uid)


func set_sculpt_mask_default(index: int, strength: float) -> bool:
	if package == null or index < 0 or index >= sculpt_layers.size():
		return fail("Invalid sculpt layer index.")
	var state := _sculpt_snapshot()
	var mask_data: Variant = (state[index] as Dictionary).get("mask", null)
	if not mask_data is Dictionary:
		return fail("Sculpt layer has no mask.")
	if not is_finite(strength) or strength < 0.0 or strength > 1.0:
		return fail("Invalid sculpt mask strength.")
	(mask_data as Dictionary)["default"] = strength
	return _commit_sculpt_layers(state, active_sculpt_uid)


func _mask_op_guard_sculpt(index: int) -> Array:
	if package == null or index < 0 or index >= sculpt_layers.size():
		fail("Invalid sculpt layer index.")
		return []
	if has_active_edit_gesture():
		fail("Finish the current edit gesture before editing a sculpt mask.")
		return []
	var state := _sculpt_snapshot()
	var mask_data: Variant = (state[index] as Dictionary).get("mask", null)
	if not mask_data is Dictionary:
		fail("Sculpt layer has no mask.")
		return []
	return state


func fill_sculpt_mask(index: int, strength: float) -> bool:
	var state := _mask_op_guard_sculpt(index)
	if state.is_empty() or not is_finite(strength) or strength < 0.0 or strength > 1.0:
		return fail("Invalid sculpt mask fill strength.")
	var mask_data: Dictionary = (state[index] as Dictionary)["mask"]
	mask_data["default"] = strength
	mask_data["samples"] = {}
	return _commit_sculpt_layers(state, active_sculpt_uid)


func clear_sculpt_mask_overrides(index: int) -> bool:
	var state := _mask_op_guard_sculpt(index)
	if state.is_empty():
		return false
	var mask_data: Dictionary = (state[index] as Dictionary)["mask"]
	(mask_data["samples"] as Dictionary).clear()
	return _commit_sculpt_layers(state, active_sculpt_uid)


func invert_sculpt_mask(index: int) -> bool:
	var state := _mask_op_guard_sculpt(index)
	if state.is_empty():
		return false
	var mask_data: Dictionary = (state[index] as Dictionary)["mask"]
	var new_default := 1.0 - float(mask_data["default"])
	var inverted: Dictionary = {}
	for key: Variant in (mask_data["samples"] as Dictionary):
		var value := 1.0 - float((mask_data["samples"] as Dictionary)[key])
		if not is_equal_approx(value, new_default):
			inverted[key] = value
	mask_data["default"] = new_default
	mask_data["samples"] = inverted
	return _commit_sculpt_layers(state, active_sculpt_uid)


func _mask_stroke_live_base(index: int) -> float:
	return float(edits.get(index, base_heights[index]))


## Sculpt masks reuse the sculpt-owned live preview. Admission is strict: a
## foreign preview, another stroke or a staged opacity gesture all refuse, but
## an existing sculpt-owned preview is compatible and may stay visible.
func begin_sculpt_mask_stroke() -> bool:
	if package == null or has_active_edit_transaction() or has_staged_opacity_gesture():
		return fail("Finish the current edit before painting a sculpt mask.")
	if has_active_preview_context() and preview_owner != "sculpt" and not _sculpt_live_preview \
		and not (_grayscale_mask_active and _grayscale_domain == "sculpt"):
		return fail("Cancel the foreign preview before painting a sculpt mask.")
	var index := sculpt_index_by_uid(active_sculpt_uid)
	if index < 0 or (sculpt_layers[index] as Dictionary).get("mask", null) == null:
		return fail("Select a sculpt layer with a mask.")
	_sculpt_mask_restore_preview = has_preview() and preview_owner == "sculpt" and not _sculpt_live_preview
	sculpt_mask_stroke_active = true
	_sculpt_mask_before = _sculpt_snapshot()
	_sculpt_mask_uid = active_sculpt_uid
	_sculpt_mask_journal = {}
	_sculpt_mask_journal_present = {}
	return true


## One dab blends toward `target_strength` at every affected sample; the blend
## step is `brush_weight × flow`. BrushPanel feeds pressure × hold into `flow`,
## never into the target, so Reveal and Hide move samples the same distance:
## 20% flow takes 0 -> 0.2 and 1 -> 0.8 at the brush centre. Sparse overrides
## equal to the mask default are removed. Only touched samples are journalled;
## an invalid dab rolls back this dab alone.
func sculpt_mask_dab(point: Vector2, radius_m: float, target_strength: float, shape := BrushShape.BELL, flow := 1.0) -> bool:
	if not sculpt_mask_stroke_active or not is_finite(target_strength) \
		or target_strength < 0.0 or target_strength > 1.0 \
		or not is_finite(flow) or flow < 0.0 or flow > 1.0 \
		or not point.is_finite() or not is_finite(radius_m) \
		or radius_m <= 0.0 or radius_m > 256.0:
		return fail("Invalid sculpt mask dab.")
	var terrain := package.terrain
	var region := brush_region(point, radius_m)
	if not region.has_area():
		return true
	var radius := radius_m / terrain.SPACING
	var index_active := sculpt_index_by_uid(_sculpt_mask_uid)
	if index_active < 0:
		return fail("The masked sculpt layer is no longer available.")
	var mask_data: Dictionary = (sculpt_layers[index_active] as Dictionary)["mask"]
	var samples: Dictionary = mask_data["samples"]
	var default_value := float(mask_data["default"])
	var journal: Dictionary = {}
	var journal_present: Dictionary = {}
	var changed_indices: Array[int] = []
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var weight := brush_weight(point - Vector2(x, z), radius, shape)
			if weight <= 0.0:
				continue
			var sample_index := z * terrain.dimensions.x + x
			if sample_index < 0 or sample_index >= terrain.heights.size():
				continue
			if not sample_in_mask_selection(x, z):
				continue
			var previous := float(samples.get(sample_index, default_value))
			var was_present := samples.has(sample_index)
			var next := clampf(lerpf(previous, target_strength, clampf(weight * flow, 0.0, 1.0)), 0.0, 1.0)
			if is_equal_approx(next, default_value):
				if not was_present:
					continue
			elif is_equal_approx(next, previous):
				continue
			if not journal.has(sample_index):
				journal[sample_index] = previous
				journal_present[sample_index] = was_present
			if is_equal_approx(next, default_value):
				samples.erase(sample_index)
			else:
				samples[sample_index] = next
			changed_indices.append(sample_index)
	if changed_indices.is_empty():
		return true
	if not Sculpt.validate_stack([sculpt_layers[index_active]], terrain.heights.size()):
		for restore_index: int in journal:
			if bool(journal_present[restore_index]):
				samples[restore_index] = float(journal[restore_index])
			else:
				samples.erase(restore_index)
		return fail("Invalid sculpt mask sample produced by stroke.")
	for restore_index: int in journal:
		if not _sculpt_mask_journal.has(restore_index):
			_sculpt_mask_journal[restore_index] = journal[restore_index]
			_sculpt_mask_journal_present[restore_index] = journal_present[restore_index]
	sculpt_revision += 1
	_update_sculpt_live_preview(changed_indices)
	_refresh_grayscale_indices("sculpt", changed_indices)
	return true


func end_sculpt_mask_stroke() -> bool:
	if not sculpt_mask_stroke_active:
		return false
	var before := _sculpt_mask_before
	var after := _sculpt_snapshot()
	var uid := _sculpt_mask_uid
	var changed := after != before
	var restore := _sculpt_mask_restore_preview
	var had_live := _sculpt_live_preview
	var touched_indices: Array[int] = []
	for index: int in _sculpt_mask_journal:
		touched_indices.append(index)
	sculpt_mask_stroke_active = false
	_sculpt_mask_before = []
	_sculpt_mask_uid = -1
	_sculpt_mask_journal = {}
	_sculpt_mask_journal_present = {}
	_sculpt_mask_restore_preview = false
	# Keep the final composed surface visible before releasing stroke ownership.
	if had_live:
		_sculpt_live_preview = true
		preview_owner = "sculpt"
		preview_source_revision = document_id_source_revision()
		preview_sculpt_revision = sculpt_revision
		_update_sculpt_live_preview(touched_indices)
	_clear_sculpt_live_preview()
	if changed:
		push_history({"sculpt": true, "before": before, "after": after,
			"active_before": uid, "active_after": active_sculpt_uid})
	if sculpt_layers.size() > 0 and not Sculpt.compose(base_heights, sculpt_layers,
		minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0), edits).is_empty():
		sculpt_preview()
	elif restore:
		_mark_empty_sculpt_composition()
	return true


func cancel_sculpt_mask_stroke() -> void:
	if not sculpt_mask_stroke_active:
		return
	var before := _sculpt_mask_before
	var uid := _sculpt_mask_uid
	var restore := _sculpt_mask_restore_preview
	sculpt_mask_stroke_active = false
	_sculpt_mask_before = []
	_sculpt_mask_uid = -1
	_sculpt_mask_journal = {}
	_sculpt_mask_journal_present = {}
	_sculpt_mask_restore_preview = false
	_clear_sculpt_live_preview()
	_apply_sculpt_layers(before, uid)
	if restore and sculpt_layers.size() > 0:
		sculpt_preview()


func _mark_empty_sculpt_composition() -> void:
	# An active sculpt composition can legitimately equal the baseline (e.g. a
	# default-zero mask). Keep ownership explicit so mask OFF restores the delta
	# without confusing an empty result with "no compositor".
	_sculpt_composition_active = true
	preview_owner = "sculpt"
	preview_source_revision = document_id_source_revision()
	preview_sculpt_revision = sculpt_revision


func sculpt_preview() -> bool:
	if package == null or has_active_edit_transaction() or sculpt_layers.is_empty():
		return fail("Create a sculpt layer before previewing.")
	if has_active_preview_context() and preview_owner != "" and preview_owner != "sculpt":
		return fail("Finish the current preview before previewing sculpt layers.")
	if _sculpt_live_preview:
		_clear_sculpt_live_preview()
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var values := Sculpt.compose(base_heights, _sculpt_solo_stack(), limit, edits)
	if values.is_empty():
		if _sculpt_composition_active:
			_mark_empty_sculpt_composition()
			return true
		return fail("The sculpt layer has no deltas to preview.")
	return show_preview(values, {}, "sculpt")


## Final terrain heights for a lossless native export: committed edits plus every
## enabled sculpt layer and non-destructive shape layer, evaluated through the same
## deterministic composers as the preview. The document and its Undo history stay
## untouched; a composition error is reported through shape_export_error().
func export_heights() -> Dictionary:
	_shape_export_error = ""
	_shader_export_error = ""
	var result := edits.duplicate()
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	if not sculpt_layers.is_empty():
		var values := Sculpt.compose(base_heights, sculpt_layers, limit, edits)
		for index: int in values:
			result[index] = values[index]
	if not shape_layers.is_empty():
		var baseline := shape_baseline()
		var composed := ShapeLayers.compose(shape_layers, package.terrain.dimensions, package.terrain.origin, baseline, limit, package.granularity)
		if not String(composed.get("error", "")).is_empty():
			_shape_export_error = String(composed["error"])
			return result
		for index: int in composed["values"]:
			result[index] = composed["values"][index]
	if not shader_layers.is_empty():
		var shader_out := _compose_shader_layers()
		if not _shader_export_error.is_empty():
			return result
		var s_heights: Dictionary = shader_out.get("heights", {})
		for idx_v in s_heights:
			var index := int(idx_v)
			if index < 0 or index >= base_heights.size():
				continue
			var cur_h := float(result.get(index, base_heights[index]))
			var next_h := snappedf(cur_h + float(s_heights[idx_v]), package.granularity)
			if not is_finite(next_h) or absf(next_h) > limit:
				_shader_export_error = "Shader layer height delta exceeds terrain height range."
				return result
			result[index] = next_h
	return result


func shader_export_error() -> String:
	return _shader_export_error


## Deterministic committed height baseline fed into Shader Graph terrain inputs
## (TerrainHeight / TerrainSlope / TerrainNormal / TerrainCurvature):
## Native base + committed edits -> enabled Sculpt Layers -> enabled Shape Layers.
## Never reads transient preview buffers and never recurses on Shader Layers.
func shader_height_baseline() -> PackedFloat32Array:
	var baseline := shape_baseline()
	if package == null or package.terrain == null or shape_layers.is_empty():
		return baseline
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var composed := ShapeLayers.compose(shape_layers, package.terrain.dimensions, package.terrain.origin, baseline, limit, package.granularity)
	if not String(composed.get("error", "")).is_empty():
		_shape_export_error = String(composed["error"])
		return baseline
	for index: int in composed["values"]:
		baseline[index] = composed["values"][index]
	return baseline


func _compose_shader_layers(preview_only: bool = false) -> Dictionary:
	_shader_export_error = ""
	var out_heights := {}
	var out_colors := {}
	var out_tiles := {}
	if package == null or package.terrain == null or shader_layers.is_empty():
		return {"heights": out_heights, "colors": out_colors, "tiles": out_tiles}
	# NS17 Wave G (T-245): solo filters the stack for PREVIEW composition
	# only. Export callers pass preview_only=false and always compose every
	# enabled layer, matching the shape/sculpt/color solo contract.
	var stack: Array = _shader_solo_stack() if preview_only else shader_layers
	var any_enabled := false
	for item_v in stack:
		if item_v is Dictionary and bool((item_v as Dictionary).get("enabled", true)) and float((item_v as Dictionary).get("opacity", 1.0)) > 0.0:
			any_enabled = true
			break
	if not any_enabled:
		return {"heights": out_heights, "colors": out_colors, "tiles": out_tiles}
	var terrain := package.terrain
	var cache_key := "%d:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d" % [
		document_id, shader_revision, edit_revision, sculpt_revision, shape_revision, color_revision,
		edits.size(), terrain.color_edits.size(), terrain.color_edits.hash(),
		terrain.tile_edits.size(), terrain.tile_edits.hash(),
		shader_solo_uid if preview_only else 0,
	]
	if _shader_compose_cache_key == cache_key and not _shader_compose_cache.is_empty():
		return _shader_compose_cache
	var height_baseline := shader_height_baseline()
	if not _shape_export_error.is_empty():
		_shader_export_error = _shape_export_error
		return {"heights": {}, "colors": {}, "tiles": {}}
	# Composition order: Native committed RGB -> enabled Color Layers -> enabled Shader Layers.
	var accum_colors := ColorLayers.compose_all(terrain, color_layers, terrain.color_edits)
	var accum_tiles := terrain.tile_edits.duplicate()
	var full := Rect2i(Vector2i.ZERO, terrain.dimensions)
	var runner := ShaderGraph.new()
	for item_v in stack:
		if not item_v is Dictionary:
			continue
		var item: Dictionary = item_v
		if not bool(item.get("enabled", true)):
			continue
		var opacity := clampf(float(item.get("opacity", 1.0)), 0.0, 1.0)
		if opacity <= 0.0:
			continue
		var res := runner.evaluate_region(item.get("graph", {}) as Dictionary, terrain, full, "", height_baseline, accum_colors, accum_tiles)
		if not bool(res.get("ok", false)):
			_shader_export_error = "Shader layer '%s': %s" % [String(item.get("name", "Shader")), String(res.get("error", "evaluation failed"))]
			return {"heights": {}, "colors": {}, "tiles": {}}
		for idx_v in res.get("heights", {}):
			var idx := int(idx_v)
			out_heights[idx] = float(out_heights.get(idx, 0.0)) + float(res["heights"][idx_v]) * opacity
		var color_raw: Dictionary = res.get("color_raw", {})
		var color_masks: Dictionary = res.get("color_masks", {})
		var res_colors: Dictionary = res.get("colors", {})
		var has_partial_masks := not color_masks.is_empty()
		for idx_v in res_colors:
			var idx := int(idx_v)
			var src_rgb := int(color_raw[idx]) if (has_partial_masks and color_raw.has(idx)) else int(res_colors[idx_v])
			var mask_val := clampf(float(color_masks[idx]), 0.0, 1.0) if (has_partial_masks and color_masks.has(idx)) else 1.0
			var eff_alpha := clampf(mask_val * opacity, 0.0, 1.0)
			if eff_alpha <= 0.001:
				continue
			var blended: int
			if eff_alpha >= 0.999:
				blended = src_rgb
			else:
				var dst_rgb := int(accum_colors[idx]) if accum_colors.has(idx) else terrain.committed_material_value(Terrain.Layer.COLOR, idx)
				blended = ColorLayers.blend_word(dst_rgb, src_rgb, eff_alpha)
			accum_colors[idx] = blended
			out_colors[idx] = blended
		# Discrete tile slot policy: integer tile IDs cannot be continuously blended;
		# opacity < 0.5 suppresses writes, opacity >= 0.5 assigns the discrete base slot
		# while preserving upper native tile layer nibbles.
		if opacity >= 0.5:
			for blk_v in res.get("tiles", {}):
				var blk := int(blk_v)
				var base_word := int(accum_tiles[blk]) if accum_tiles.has(blk) else terrain.committed_material_value(Terrain.Layer.TILES, blk)
				var next_word := (base_word & 0xfff0) | (int(res["tiles"][blk_v]) & 15)
				accum_tiles[blk] = next_word
				out_tiles[blk] = next_word
	var composed := {"heights": out_heights, "colors": out_colors, "tiles": out_tiles}
	_shader_compose_cache_key = cache_key
	_shader_compose_cache = composed
	return composed


func shape_export_error() -> String:
	return _shape_export_error


## JSON-safe shape-layer records for project persistence.
func shape_layers_record() -> Array:
	var out: Array = []
	for item: Dictionary in shape_layers:
		out.append(ShapeLayers.serialize(item))
	return out


## Committed composition used as the base for shape-layer deltas: base heights plus
## height edits plus every enabled sculpt layer. Never reads the preview buffers, so
## Live recomputation cannot compound itself.
func shape_baseline() -> PackedFloat32Array:
	var baseline := base_heights.duplicate()
	for index: int in edits:
		baseline[index] = float(edits[index])
	if not sculpt_layers.is_empty():
		var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
		var values := Sculpt.compose(base_heights, sculpt_layers, limit, edits)
		for index: int in values:
			baseline[index] = values[index]
	return baseline


func _shape_snapshot() -> Array:
	var out: Array = []
	for item: Dictionary in shape_layers:
		out.append(ShapeLayers.normalize(item))
	return out


func _apply_shape_layers(state: Array) -> void:
	shape_layers = []
	for item in state:
		if item is Dictionary:
			shape_layers.append(ShapeLayers.normalize(item))
	if shape_solo_uid != 0 and shape_layer_index(shape_solo_uid) < 0:
		shape_solo_uid = 0
	shape_revision += 1
	shape_layers_changed.emit()


func _commit_shape_layers(state: Array, next_uid: int) -> void:
	var before := _shape_snapshot()
	var after: Array = []
	for item in state:
		after.append(ShapeLayers.normalize(item as Dictionary))
	var before_uid := next_shape_uid
	_apply_shape_layers(after)
	next_shape_uid = next_uid
	push_history({
		"shape_layers": {
			"before": before,
			"after": after.duplicate(true),
			"uid_before": before_uid,
			"uid_after": next_uid,
		},
	})


func shape_layer_index(uid: int) -> int:
	for index in shape_layers.size():
		if int((shape_layers[index] as Dictionary).get("uid", 0)) == uid:
			return index
	return -1


func shape_layer_by_uid(uid: int) -> Dictionary:
	var index := shape_layer_index(uid)
	return shape_layers[index] if index >= 0 else {}


func add_shape_layer(params: Dictionary, batch: Dictionary, name: String = "") -> int:
	if package == null or has_active_edit_gesture():
		fail("Finish the current edit gesture before adding a shape layer.")
		return -1
	if shape_layers.size() >= ShapeLayers.MAX_LAYERS:
		fail("Too many shape layers.")
		return -1
	var candidate := ShapeLayers.layer(next_shape_uid, name)
	candidate["params"] = params.duplicate(true)
	candidate["batch"] = batch.duplicate(true)
	var error := ShapeLayers.validate_layer(candidate)
	if not error.is_empty():
		fail(error)
		return -1
	var next := _shape_snapshot()
	next.append(candidate)
	_commit_shape_layers(next, next_shape_uid + 1)
	return int(candidate["uid"])


func add_vrv_shape_layer(op: String, params: Dictionary, region: Rect2i = Rect2i(), name: String = "") -> int:
	if package == null or has_active_edit_gesture():
		fail("Finish the current edit gesture before adding a VRV shape layer.")
		return -1
	if shape_layers.size() >= ShapeLayers.MAX_LAYERS:
		fail("Too many shape layers.")
		return -1
	var candidate := ShapeLayers.normalize(ShapeLayers.vrv_layer(next_shape_uid, op, params, region, name))
	var err := ShapeLayers.validate_layer(candidate)
	if not err.is_empty():
		fail(err)
		return -1
	var next := _shape_snapshot()
	next.append(candidate)
	_commit_shape_layers(next, next_shape_uid + 1)
	return int(candidate["uid"])


func rename_shape_layer(uid: int, name: String) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	if not ShapeLayers.valid_name(name):
		return fail("Shape layer names are printable ASCII, 1-%d characters." % ShapeLayers.MAX_NAME)
	var trimmed := name.strip_edges()
	if String(shape_layers[index].get("name", "")) == trimmed:
		return true
	var next := _shape_snapshot()
	next[index]["name"] = trimmed
	_commit_shape_layers(next, next_shape_uid)
	return true


func set_shape_layer_params(uid: int, params: Dictionary, batch: Dictionary) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	var candidate := ShapeLayers.normalize(shape_layers[index])
	candidate["params"] = params.duplicate(true)
	candidate["batch"] = batch.duplicate(true)
	var error := ShapeLayers.validate_layer(candidate)
	if not error.is_empty():
		return fail(error)
	var next := _shape_snapshot()
	next[index]["params"] = candidate["params"]
	next[index]["batch"] = candidate["batch"]
	_commit_shape_layers(next, next_shape_uid)
	return true


func remove_shape_layer(uid: int) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	var next := _shape_snapshot()
	next.remove_at(index)
	_commit_shape_layers(next, next_shape_uid)
	clear_shape_layer_preview()
	return true


func set_shape_layer_enabled(uid: int, enabled: bool) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	if bool(shape_layers[index].get("enabled", true)) == enabled:
		return true
	var next := _shape_snapshot()
	next[index]["enabled"] = enabled
	_commit_shape_layers(next, next_shape_uid)
	return true


func set_shape_layer_blend(uid: int, blend: String) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	var clean := blend.strip_edges().to_lower()
	if not (clean in ShapeLayers.BLENDS):
		return fail("Shape layer blend must be add, max, min or replace.")
	if String(shape_layers[index].get("blend", "add")) == clean:
		return true
	var next := _shape_snapshot()
	next[index]["blend"] = clean
	_commit_shape_layers(next, next_shape_uid)
	return true


func set_shape_layer_opacity(uid: int, opacity: float) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	if not is_finite(opacity) or opacity < 0.0 or opacity > 1.0:
		return fail("Shape layer opacity must be between 0 and 1.")
	if is_equal_approx(float(shape_layers[index].get("opacity", 1.0)), opacity):
		return true
	var next := _shape_snapshot()
	next[index]["opacity"] = opacity
	_commit_shape_layers(next, next_shape_uid)
	return true


## Moves a layer one position earlier (-1) or later (+1) in the evaluation stack.
## Shape deltas add, so order does not change the arithmetic today; the stable order
## is still preserved for the UI and for future clamped/masked semantics.
func reorder_shape_layer(uid: int, delta: int) -> bool:
	var index := shape_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shape layer.")
	var target := clampi(index + delta, 0, shape_layers.size() - 1)
	if target == index:
		return true
	var next := _shape_snapshot()
	var record: Dictionary = next[index]
	next.remove_at(index)
	next.insert(target, record)
	_commit_shape_layers(next, next_shape_uid)
	return true


func duplicate_shape_layer(uid: int) -> int:
	var index := shape_layer_index(uid)
	if index < 0:
		fail("Choose an existing shape layer.")
		return -1
	if shape_layers.size() >= ShapeLayers.MAX_LAYERS:
		fail("Too many shape layers.")
		return -1
	var record := ShapeLayers.normalize(shape_layers[index])
	var next_uid := next_shape_uid
	record["uid"] = next_uid
	record["name"] = (String(record["name"]) + " copy").substr(0, ShapeLayers.MAX_NAME)
	var next := _shape_snapshot()
	next.insert(index + 1, record)
	_commit_shape_layers(next, next_uid + 1)
	return next_uid


## Recomputes the enabled shape layers against the committed composition and shows
## them through the shared preview pipeline with the "shape_layer" owner.
func preview_shape_layers() -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before previewing shape layers.")
	if shape_layers.is_empty():
		clear_shape_layer_preview()
		return true
	if has_preview() and preview_owner != "shape_layer":
		return fail("Finish the current preview before composing shape layers.")
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var baseline := shape_baseline()
	var active: Array = shape_layers
	if shape_solo_uid != 0:
		# Solo is an analysis preview: only the solo layer contributes to the viewport.
		active = []
		for item: Dictionary in shape_layers:
			if int(item.get("uid", 0)) == shape_solo_uid:
				active.append(item)
	var composed := ShapeLayers.compose(active, package.terrain.dimensions, package.terrain.origin, baseline, limit, package.granularity)
	if not String(composed.get("error", "")).is_empty():
		return fail(String(composed["error"]))
	var values: Dictionary = composed["values"]
	if values.is_empty():
		clear_shape_layer_preview()
		return true
	return show_preview(values, {}, "shape_layer")


func clear_shape_layer_preview() -> void:
	if has_preview() and preview_owner == "shape_layer":
		clear_preview()


## Bakes the composed shape-layer preview into height edits as one atomic transaction
## and removes the now-consumed layer records; Undo restores both.
func bake_shape_layers() -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before baking shape layers.")
	if shape_layers.is_empty():
		return fail("There are no shape layers to bake.")
	if not has_preview() or preview_owner != "shape_layer":
		return fail("Preview the shape layers before baking them.")
	if shape_solo_uid != 0:
		return fail("Exit Solo before baking: Bake consumes every layer, but the solo preview contains only one.")
	if preview_source_revision != document_id_source_revision():
		return fail("The project changed since the shape preview. Recompose before baking.")
	var heights := preview_after.duplicate()
	var history := {
		"before": preview_before.duplicate(),
		"after": heights,
		"materials": {},
		"shape_before": _shape_snapshot(),
		"shape_after": [],
		"shape_uid_before": next_shape_uid,
		"shape_uid_after": 1,
	}
	clear_preview()
	apply(heights)
	push_history(history)
	_apply_shape_layers([])
	next_shape_uid = 1
	return true


## Validates and installs saved shape layers. Rejects duplicate/invalid UIDs,
## malformed parameters, excessive layer counts and bad next-UID metadata before any
## state is changed.
func read_shape_layers(raw_layers: Variant, raw_next_uid: Variant) -> bool:
	var layers: Array = []
	if raw_layers != null:
		if not raw_layers is Array or (raw_layers as Array).size() > ShapeLayers.MAX_LAYERS:
			return fail("Invalid project shape layers.")
		for item in (raw_layers as Array):
			if not item is Dictionary:
				return fail("Invalid project shape layer record.")
			var clean := ShapeLayers.normalize(item as Dictionary)
			var error := ShapeLayers.validate_layer(clean)
			if not error.is_empty():
				return fail("Invalid project shape layer: " + error)
			layers.append(clean)
		var stack_error := ShapeLayers.validate_stack(layers)
		if not stack_error.is_empty():
			return fail("Invalid project shape layers: " + stack_error)
	var next_uid := 1
	for item: Dictionary in layers:
		next_uid = maxi(next_uid, int(item["uid"]) + 1)
	if raw_next_uid != null and (raw_next_uid is int or raw_next_uid is float) and is_finite(float(raw_next_uid)):
		var candidate := int(float(raw_next_uid))
		if candidate <= 0 or float(candidate) != float(raw_next_uid):
			return fail("Invalid project next shape layer identity.")
		next_uid = maxi(next_uid, candidate)
	shape_layers = layers
	next_shape_uid = next_uid
	shape_revision += 1
	shape_layers_changed.emit()
	return true


## NS16 F (T-230): sculpt/color solo mirrors shape solo semantics - a
## transient analysis preview only. Export/save always compose every
## enabled layer; Bake/commit paths refuse while solo is active.
func set_sculpt_solo(uid: int) -> bool:
	if uid != 0 and sculpt_index_by_uid(uid) < 0:
		return fail("Choose an existing sculpt layer to solo.")
	if sculpt_solo_uid == uid:
		return true
	sculpt_solo_uid = uid
	sculpt_layers_changed.emit(active_sculpt_uid)
	if _sculpt_composition_active:
		sculpt_preview()
	return true


func set_color_solo(uid: int) -> bool:
	if uid != 0 and color_index_by_uid(uid) < 0:
		return fail("Choose an existing color layer to solo.")
	if color_solo_uid == uid:
		return true
	color_solo_uid = uid
	color_layers_changed.emit(active_color_uid)
	if _color_composition_active:
		color_preview()
	return true


func _sculpt_solo_stack() -> Array:
	if sculpt_solo_uid == 0:
		return sculpt_layers
	var solo: Array = []
	for item: Dictionary in sculpt_layers:
		if int(item.get("uid", 0)) == sculpt_solo_uid:
			solo.append(item)
	return solo


func _color_solo_stack() -> Array:
	if color_solo_uid == 0:
		return color_layers
	var solo: Array = []
	for item: Dictionary in color_layers:
		if int(item.get("uid", 0)) == color_solo_uid:
			solo.append(item)
	return solo


## NS17 Wave G (T-245): shader solo mirrors shape/sculpt/color solo.
## A missing uid refuses (never silently solos nothing); preview
## composition honors it via _compose_shader_layers(true), export/bake
## paths refuse or ignore it exactly like the other domains.
func set_shader_solo(uid: int) -> bool:
	if uid != 0 and shader_layer_index(uid) < 0:
		return fail("Choose an existing shader layer to solo.")
	if shader_solo_uid == uid:
		return true
	shader_solo_uid = uid
	shader_layers_changed.emit()
	return true


func _shader_solo_stack() -> Array:
	if shader_solo_uid == 0:
		return shader_layers
	var solo: Array = []
	for item: Dictionary in shader_layers:
		if int(item.get("uid", 0)) == shader_solo_uid:
			solo.append(item)
	return solo


# --- Non-destructive Procedural Terrain Shader Graph Layers (W9: R21) ---------

func _shader_snapshot() -> Array:
	var out: Array = []
	for item in shader_layers:
		if item is Dictionary:
			out.append((item as Dictionary).duplicate(true))
	return out


func _apply_shader_layers(state: Array) -> void:
	shader_layers = []
	for item in state:
		if item is Dictionary:
			shader_layers.append((item as Dictionary).duplicate(true))
	if shader_solo_uid != 0 and shader_layer_index(shader_solo_uid) < 0:
		shader_solo_uid = 0
	shader_revision += 1
	_shader_compose_cache_key = ""
	_shader_compose_cache.clear()
	shader_layers_changed.emit()


func _commit_shader_layers(state: Array, next_uid: int) -> void:
	var before := _shader_snapshot()
	var after: Array = []
	for item in state:
		after.append((item as Dictionary).duplicate(true))
	var before_uid := next_shader_uid
	_apply_shader_layers(after)
	next_shader_uid = next_uid
	push_history({
		"shader_layers": {
			"before": before,
			"after": after.duplicate(true),
			"uid_before": before_uid,
			"uid_after": next_uid,
		},
	})


## NS24 F91-06: commit several Shader Graph drafts as one atomic document
## transaction (one Undo step). Operations are validated completely before any
## layer is mutated; a rejected batch leaves shader_layers and history unchanged.
## Each op: {"action": "update"|"add", "key": String, "uid": int, "name": String, "graph": Dictionary}
func apply_shader_draft_batch(ops: Array) -> Dictionary:
	if package == null or has_active_edit_gesture():
		return {"ok": false, "error": "Finish the current edit gesture before committing Shader Graph drafts.", "results": []}
	if ops.is_empty():
		return {"ok": true, "error": "", "results": [], "undo_steps": 0}
	var validator := ShaderGraph.new()
	var planned_updates := {}
	var planned_adds: Array[Dictionary] = []
	var results: Array[Dictionary] = []
	var next_uid := maxi(next_shader_uid, 1)
	for item in shader_layers:
		if item is Dictionary:
			next_uid = maxi(next_uid, int((item as Dictionary).get("uid", 0)) + 1)
	for op_v in ops:
		if not (op_v is Dictionary):
			return {"ok": false, "error": "Invalid Shader Graph draft batch entry.", "results": []}
		var op: Dictionary = op_v
		var action := String(op.get("action", ""))
		var graph_v: Variant = op.get("graph", {})
		if not (graph_v is Dictionary):
			return {"ok": false, "error": "Shader Graph draft has a malformed graph payload.", "results": []}
		var graph_dict: Dictionary = graph_v
		if not validator.validate_graph(graph_dict):
			return {"ok": false, "error": "Shader Graph draft is invalid: " + validator.error, "results": []}
		var ready_err := validator.evaluation_ready_error(graph_dict)
		if not ready_err.is_empty():
			return {"ok": false, "error": "Shader Graph draft is not evaluation-ready: " + ready_err, "results": []}
		var clean_graph := ShaderGraph.serialize_graph(graph_dict)
		var key := String(op.get("key", ""))
		if action == "update":
			var uid := int(op.get("uid", -1))
			var index := shader_layer_index(uid)
			if index < 0:
				return {"ok": false, "error": "Target Shader Layer #%d was removed." % uid, "results": []}
			if planned_updates.has(uid):
				return {"ok": false, "error": "Duplicate batch entry for Shader Layer #%d." % uid, "results": []}
			var upd_name := String(op.get("name", "")).strip_edges()
			if not upd_name.is_empty() and not ShapeLayers.valid_name(upd_name):
				return {"ok": false, "error": "Invalid Shader Layer name.", "results": []}
			planned_updates[uid] = {"graph": clean_graph, "name": upd_name}
			results.append({"action": "update", "key": key, "uid": uid,
				"name": upd_name if not upd_name.is_empty() else String((shader_layers[index] as Dictionary).get("name", ""))})
		elif action == "add":
			if shader_layers.size() + planned_adds.size() >= MAX_SHADER_LAYERS:
				return {"ok": false, "error": "Too many shader layers (max %d)." % MAX_SHADER_LAYERS, "results": []}
			var add_name := String(op.get("name", "")).strip_edges()
			if add_name.is_empty():
				add_name = "Terrain Shader %d" % next_uid
			if not ShapeLayers.valid_name(add_name):
				return {"ok": false, "error": "Invalid Shader Layer name.", "results": []}
			var new_uid := next_uid
			next_uid += 1
			planned_adds.append({"uid": new_uid, "name": add_name, "graph": clean_graph})
			results.append({"action": "add", "key": key, "uid": new_uid, "name": add_name})
		else:
			return {"ok": false, "error": "Unsupported Shader Graph draft batch action '%s'." % action, "results": []}
	var next := _shader_snapshot()
	for uid_v in planned_updates:
		var uid := int(uid_v)
		var index := shader_layer_index(uid)
		if index < 0:
			return {"ok": false, "error": "Target Shader Layer #%d was removed." % uid, "results": []}
		next[index]["graph"] = (planned_updates[uid] as Dictionary)["graph"]
		var upd_name := String((planned_updates[uid] as Dictionary)["name"])
		if not upd_name.is_empty():
			next[index]["name"] = upd_name
	for add_v in planned_adds:
		next.append({
			"uid": int(add_v["uid"]),
			"name": String(add_v["name"]),
			"enabled": true,
			"opacity": 1.0,
			"graph": (add_v["graph"] as Dictionary).duplicate(true),
		})
	_commit_shader_layers(next, next_uid)
	return {"ok": true, "error": "", "results": results, "undo_steps": 1}


func shader_layer_index(uid: int) -> int:
	for index in shader_layers.size():
		if int((shader_layers[index] as Dictionary).get("uid", 0)) == uid:
			return index
	return -1


func shader_layer_by_uid(uid: int) -> Dictionary:
	var index := shader_layer_index(uid)
	return shader_layers[index] if index >= 0 else {}


func add_shader_layer(name: String, graph_dict: Dictionary) -> int:
	if package == null or has_active_edit_gesture():
		fail("Finish the current edit gesture before adding a shader layer.")
		return -1
	if shader_layers.size() >= MAX_SHADER_LAYERS:
		fail("Too many shader layers (max %d)." % MAX_SHADER_LAYERS)
		return -1
	var validator := ShaderGraph.new()
	if not validator.validate_graph(graph_dict):
		fail(validator.error)
		return -1
	var ready_err := validator.evaluation_ready_error(graph_dict)
	if not ready_err.is_empty():
		fail(ready_err)
		return -1
	var clean_name := name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Terrain Shader %d" % next_shader_uid
	if not ShapeLayers.valid_name(clean_name):
		fail("Shader layer names are printable ASCII, 1-64 characters.")
		return -1
	var uid := next_shader_uid
	var rec := {
		"uid": uid,
		"name": clean_name,
		"enabled": true,
		"opacity": 1.0,
		"graph": ShaderGraph.serialize_graph(graph_dict),
	}
	var next := _shader_snapshot()
	next.append(rec)
	_commit_shader_layers(next, uid + 1)
	return uid


func update_shader_layer_graph(uid: int, graph_dict: Dictionary) -> bool:
	var index := shader_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shader layer.")
	var validator := ShaderGraph.new()
	if not validator.validate_graph(graph_dict):
		return fail(validator.error)
	var ready_err := validator.evaluation_ready_error(graph_dict)
	if not ready_err.is_empty():
		return fail(ready_err)
	var next := _shader_snapshot()
	next[index]["graph"] = ShaderGraph.serialize_graph(graph_dict)
	_commit_shader_layers(next, next_shader_uid)
	return true


func rename_shader_layer(uid: int, name: String) -> bool:
	var index := shader_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shader layer.")
	if not ShapeLayers.valid_name(name):
		return fail("Shader layer names are printable ASCII, 1-64 characters.")
	var trimmed := name.strip_edges()
	if String(shader_layers[index].get("name", "")) == trimmed:
		return true
	var next := _shader_snapshot()
	next[index]["name"] = trimmed
	_commit_shader_layers(next, next_shader_uid)
	return true


func remove_shader_layer(uid: int) -> bool:
	var index := shader_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shader layer.")
	var next := _shader_snapshot()
	next.remove_at(index)
	_commit_shader_layers(next, next_shader_uid)
	return true


## NS23 Wave D: duplicate a shader layer (graph, name, opacity, enabled) with a
## fresh stable UID, inserted directly after its source. One undo step.
func duplicate_shader_layer(uid: int) -> int:
	var index := shader_layer_index(uid)
	if index < 0:
		fail("Choose an existing shader layer.")
		return -1
	if package == null or has_active_edit_gesture():
		fail("Finish the current edit gesture before duplicating shader layers.")
		return -1
	if shader_layers.size() >= MAX_SHADER_LAYERS:
		fail("Too many shader layers (max %d)." % MAX_SHADER_LAYERS)
		return -1
	var next := _shader_snapshot()
	var new_uid := next_shader_uid
	var copy: Dictionary = (next[index] as Dictionary).duplicate(true)
	copy["uid"] = new_uid
	var clean_name := _duplicate_layer_name(String(copy.get("name", "Shader")), ShapeLayers.MAX_NAME)
	if not ShapeLayers.valid_name(clean_name):
		clean_name = "Shader %d copy" % new_uid
	copy["name"] = clean_name
	next.insert(index + 1, copy)
	_commit_shader_layers(next, new_uid + 1)
	return new_uid


func set_shader_layer_enabled(uid: int, enabled: bool) -> bool:
	var index := shader_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shader layer.")
	if bool(shader_layers[index].get("enabled", true)) == enabled:
		return true
	var next := _shader_snapshot()
	next[index]["enabled"] = enabled
	_commit_shader_layers(next, next_shader_uid)
	return true


func set_shader_layer_opacity(uid: int, opacity: float) -> bool:
	var index := shader_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shader layer.")
	if not is_finite(opacity) or opacity < 0.0 or opacity > 1.0:
		return fail("Shader layer opacity must be between 0 and 1.")
	if is_equal_approx(float(shader_layers[index].get("opacity", 1.0)), opacity):
		return true
	var next := _shader_snapshot()
	next[index]["opacity"] = opacity
	_commit_shader_layers(next, next_shader_uid)
	return true


func reorder_shader_layer(uid: int, delta: int) -> bool:
	var index := shader_layer_index(uid)
	if index < 0:
		return fail("Choose an existing shader layer.")
	var target := clampi(index + delta, 0, shader_layers.size() - 1)
	if target == index:
		return true
	var next := _shader_snapshot()
	var rec: Dictionary = next[index]
	next.remove_at(index)
	next.insert(target, rec)
	_commit_shader_layers(next, next_shader_uid)
	return true


func shader_layers_record() -> Array:
	var out: Array = []
	for item_v in shader_layers:
		if item_v is Dictionary:
			var item: Dictionary = item_v
			out.append({
				"uid": int(item.get("uid", 0)),
				"name": String(item.get("name", "")),
				"enabled": bool(item.get("enabled", true)),
				"opacity": float(item.get("opacity", 1.0)),
				"graph": ShaderGraph.serialize_graph(item.get("graph", {}) as Dictionary),
			})
	return out


func read_shader_layers(raw_layers: Variant, raw_next_uid: Variant) -> bool:
	var loaded: Array = []
	var seen := {}
	if raw_layers != null:
		if not raw_layers is Array or (raw_layers as Array).size() > MAX_SHADER_LAYERS:
			return fail("Invalid project shader layers.")
		var validator := ShaderGraph.new()
		for item in (raw_layers as Array):
			if not item is Dictionary:
				return fail("Invalid project shader layer record.")
			var d: Dictionary = item
			var uid := int(d.get("uid", 0))
			if uid <= 0 or seen.has(uid):
				return fail("Invalid or duplicate shader layer identity.")
			seen[uid] = true
			var lname := String(d.get("name", "")).strip_edges()
			if not ShapeLayers.valid_name(lname):
				return fail("Invalid shader layer name.")
			var op := float(d.get("opacity", 1.0))
			if not is_finite(op) or op < 0.0 or op > 1.0:
				return fail("Invalid shader layer opacity.")
			var g := ShaderGraph.deserialize_graph(d.get("graph", {}))
			if g.is_empty() or not validator.validate_graph(g):
				return fail("Invalid shader layer graph: " + validator.error)
			var ready_err := validator.evaluation_ready_error(g)
			if not ready_err.is_empty():
				return fail("Invalid shader layer graph: " + ready_err)
			loaded.append({
				"uid": uid,
				"name": lname,
				"enabled": bool(d.get("enabled", true)),
				"opacity": op,
				"graph": g,
			})
	var next_uid := 1
	for item: Dictionary in loaded:
		next_uid = maxi(next_uid, int(item["uid"]) + 1)
	if raw_next_uid != null and (raw_next_uid is int or raw_next_uid is float) and is_finite(float(raw_next_uid)):
		var cand := int(float(raw_next_uid))
		if cand <= 0 or float(cand) != float(raw_next_uid):
			return fail("Invalid project next shader layer identity.")
		next_uid = maxi(next_uid, cand)
	shader_layers = loaded
	next_shader_uid = next_uid
	shader_revision += 1
	_shader_compose_cache_key = ""
	_shader_compose_cache.clear()
	shader_layers_changed.emit()
	return true


## Honest per-domain export capability report: distinguishes layers that bake into
## native TER/BZN/WAT/SKY from strictly editor-only organizational or preview data.
func export_effects_report() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if package == null:
		return rows
	for sc_v in sculpt_layers:
		var sc: Dictionary = sc_v
		var on := bool(sc.get("enabled", true))
		rows.append({
			"domain": "sculpt_layer",
			"uid": int(sc.get("uid", 0)),
			"name": String(sc.get("name", "Sculpt")),
			"enabled": on,
			"classification": "BAKED_TO_TER" if on else "EDITOR_ONLY",
			"native_file": package.terrain_name if on else "",
			"detail": "Composes %d height delta(s) at %d%% into TER v5 on export." % [(sc.get("deltas", {}) as Dictionary).size(), int(round(float(sc.get("opacity", 1.0)) * 100.0))] if on else "Muted: stored in .bzmag only, omitted from native TER.",
		})
	for cl_v in color_layers:
		var cl: Dictionary = cl_v
		var on := bool(cl.get("enabled", true))
		rows.append({
			"domain": "color_layer",
			"uid": int(cl.get("uid", 0)),
			"name": String(cl.get("name", "Color")),
			"enabled": on,
			"classification": "BAKED_TO_TER" if on else "EDITOR_ONLY",
			"native_file": package.terrain_name if on else "",
			"detail": "Composes %d RGB sample(s) at %d%% into TER v5 vertex color." % [(cl.get("samples", {}) as Dictionary).size(), int(round(float(cl.get("opacity", 1.0)) * 100.0))] if on else "Muted: stored in .bzmag only, omitted from native TER.",
		})
	for sh_v in shape_layers:
		var sh: Dictionary = sh_v
		var on := bool(sh.get("enabled", true))
		var kind_lbl := "VRV Shape" if ShapeLayers.is_vrv_layer(sh) else "Slope Shape"
		rows.append({
			"domain": "shape_layer",
			"uid": int(sh.get("uid", 0)),
			"name": String(sh.get("name", "Shape")),
			"enabled": on,
			"classification": "BAKED_TO_TER" if on else "EDITOR_ONLY",
			"native_file": package.terrain_name if on else "",
			"detail": "%s (%s · %d%%) composes into TER v5 heights on export." % [kind_lbl, String(sh.get("blend", "add")), int(round(float(sh.get("opacity", 1.0)) * 100.0))] if on else "Muted: stored in .bzmag only, omitted from native TER.",
		})
	for sg_v in shader_layers:
		var sg: Dictionary = sg_v
		var on := bool(sg.get("enabled", true))
		var g: Dictionary = sg.get("graph", {}) as Dictionary
		var native_outs: Array[String] = []
		var has_preview_only := false
		for n_v in g.get("nodes", []):
			if n_v is Dictionary:
				var nt := String((n_v as Dictionary).get("type", ""))
				if nt in ["OutputColor", "OutputTile", "OutputHeightDelta"]:
					native_outs.append(nt)
				elif nt == "OutputShaderPreview":
					has_preview_only = true
		var bakes := on and not native_outs.is_empty() and float(sg.get("opacity", 1.0)) > 0.0
		rows.append({
			"domain": "shader_layer",
			"uid": int(sg.get("uid", 0)),
			"name": String(sg.get("name", "Shader")),
			"enabled": on,
			"classification": "BAKED_TO_TER" if bakes else "EDITOR_ONLY",
			"native_file": package.terrain_name if bakes else "",
			"detail": ("Tier B bakes %s to TER v5%s." % [", ".join(native_outs), " (OutputShaderPreview stays editor-only)" if has_preview_only else ""]) if bakes else ("Tier A Editor-Only preview (never alters native TER)." if on else "Muted shader layer (.bzmag only)."),
		})
	if not layers.is_empty():
		var any_node_enabled := false
		for raw_layer_v in layers:
			if raw_layer_v is Dictionary and bool((raw_layer_v as Dictionary).get("enabled", true)):
				any_node_enabled = true
				break
		rows.append({
			"domain": "node_layers",
			"uid": 0,
			"name": "Procedural Node Layers (%d)" % layers.size(),
			"enabled": any_node_enabled,
			"classification": "EDITOR_ONLY",
			"native_file": "",
			"detail": "Node graph stack stays in .bzmag; use Node Studio Bake to commit a preview region into TER heights/color/tiles. Unbaked node layers are never silently applied to native export.",
		})
	if not object_groups.is_empty():
		rows.append({
			"domain": "object_groups",
			"uid": 0,
			"name": "Object Logical Groups (%d)" % object_groups.size(),
			"enabled": true,
			"classification": "EDITOR_ONLY",
			"native_file": "",
			"detail": "Editor-only organization/visibility in .bzmag; zero synthetic BZN pointers exported.",
		})
	if not shape_groups.is_empty():
		rows.append({
			"domain": "shape_groups",
			"uid": 0,
			"name": "Shape Logical Groups (%d)" % shape_groups.size(),
			"enabled": true,
			"classification": "EDITOR_ONLY",
			"native_file": "",
			"detail": "Editor-only grouping in .bzmag; does not alter native TER encoding.",
		})
	if has_water_file_edits():
		rows.append({
			"domain": "water",
			"uid": 0,
			"name": "Water Edits",
			"enabled": true,
			"classification": "NATIVE_WAT",
			"native_file": package.water_name,
			"detail": "Native WAT v5 coverage/elevation edits written and reimported.",
		})
	if has_environment_edits():
		rows.append({
			"domain": "environment",
			"uid": 0,
			"name": "Environment / .SKY Edits",
			"enabled": true,
			"classification": "NATIVE_SKY" if can_edit_environment() else "EDITOR_ONLY",
			"native_file": package.sky_name if can_edit_environment() else "",
			"detail": "Native 1YKS .SKY edits written and reimported." if can_edit_environment() else "Read-only .SKY; preview only.",
		})
	if not path_edits.is_empty() or has_object_file_edits() or has_mission_dll_edit():
		rows.append({
			"domain": "mission_bzn",
			"uid": 0,
			"name": "Mission Objects / Paths / DLL",
			"enabled": true,
			"classification": "NATIVE_BZN",
			"native_file": package.bzn_name,
			"detail": "Native BZN %d binary patch written and reimported." % package.bzn_version,
		})
	return rows


# --- Shape-layer logical groups and Solo preview -----------------------------

func _duplicate_shape_groups() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for record: Dictionary in shape_groups:
		copy.append(record.duplicate(true))
	return copy


func _commit_shape_groups(next_groups: Array[Dictionary], next_uid: int) -> void:
	var before: Array = []
	for record: Dictionary in shape_groups:
		before.append(record.duplicate(true))
	var before_uid := next_shape_group_uid
	shape_groups = next_groups
	next_shape_group_uid = next_uid
	var after: Array = []
	for record: Dictionary in shape_groups:
		after.append(record.duplicate(true))
	push_history({
		"shape_groups": {
			"before": before,
			"after": after,
			"uid_before": before_uid,
			"uid_after": next_uid,
		},
	})
	shape_layers_changed.emit()


func _shape_group_cycle_free(next_groups: Array[Dictionary], uid: int, parent_uid: int) -> bool:
	if parent_uid == 0:
		return true
	if parent_uid == uid:
		return false
	var lookup := {}
	for record: Dictionary in next_groups:
		lookup[int(record.get("uid", 0))] = int(record.get("parent_uid", 0))
	var cursor := parent_uid
	for _guard in MAX_SHAPE_GROUPS + 1:
		if cursor == 0:
			return true
		if cursor == uid:
			return false
		cursor = int(lookup.get(cursor, 0))
	return false


func shape_group_index(uid: int) -> int:
	for index in shape_groups.size():
		if int((shape_groups[index] as Dictionary).get("uid", 0)) == uid:
			return index
	return -1


func shape_group_by_uid(uid: int) -> Dictionary:
	var index := shape_group_index(uid)
	return shape_groups[index] if index >= 0 else {}


func shape_group_members(uid: int) -> Array:
	var members: Array = []
	var record := shape_group_by_uid(uid)
	if record.is_empty():
		return members
	for layer_uid in record.get("members", []):
		var layer := shape_layer_by_uid(int(layer_uid))
		if not layer.is_empty():
			members.append(layer)
	return members


func shape_group_uid_for_layer(layer_uid: int) -> int:
	for record: Dictionary in shape_groups:
		if (record.get("members", []) as Array).has(layer_uid):
			return int(record.get("uid", 0))
	return 0


func valid_shape_group_name(name: String) -> bool:
	var trimmed := name.strip_edges()
	if trimmed.is_empty() or trimmed.length() > 64:
		return false
	for i in trimmed.length():
		var code := trimmed.unicode_at(i)
		if code < 32 or code > 126:
			return false
	return true


func add_shape_group(name: String) -> int:
	if package == null:
		return -1
	if shape_groups.size() >= MAX_SHAPE_GROUPS:
		fail("Too many shape-layer groups.")
		return -1
	var trimmed := name.strip_edges()
	if trimmed.is_empty():
		trimmed = "Shape Group %d" % next_shape_group_uid
	if not valid_shape_group_name(trimmed):
		fail("Group names are printable ASCII, 1-64 characters.")
		return -1
	var next := _duplicate_shape_groups()
	var uid := next_shape_group_uid
	next.append({"uid": uid, "name": trimmed, "parent_uid": 0, "members": []})
	_commit_shape_groups(next, uid + 1)
	return uid


func rename_shape_group(uid: int, name: String) -> bool:
	var index := shape_group_index(uid)
	if index < 0:
		return fail("Choose an existing shape-layer group.")
	if not valid_shape_group_name(name):
		return fail("Group names are printable ASCII, 1-64 characters.")
	var trimmed := name.strip_edges()
	if String(shape_groups[index].get("name", "")) == trimmed:
		return true
	var next := _duplicate_shape_groups()
	next[index]["name"] = trimmed
	_commit_shape_groups(next, next_shape_group_uid)
	return true


func remove_shape_group(uid: int) -> bool:
	var index := shape_group_index(uid)
	if index < 0:
		return fail("Choose an existing shape-layer group.")
	var parent_uid := int(shape_groups[index].get("parent_uid", 0))
	var next: Array[Dictionary] = []
	for record: Dictionary in shape_groups:
		if int(record.get("uid", 0)) == uid:
			continue
		var entry := record.duplicate(true)
		if int(entry.get("parent_uid", 0)) == uid:
			entry["parent_uid"] = parent_uid
		next.append(entry)
	_commit_shape_groups(next, next_shape_group_uid)
	return true


func set_shape_group_parent(uid: int, parent_uid: int) -> bool:
	var index := shape_group_index(uid)
	if index < 0:
		return fail("Choose an existing shape-layer group.")
	if parent_uid != 0 and shape_group_index(parent_uid) < 0:
		return fail("Choose an existing parent group or no parent.")
	if not _shape_group_cycle_free(shape_groups, uid, parent_uid):
		return fail("A group cannot be parented under itself or its own descendant.")
	if int(shape_groups[index].get("parent_uid", 0)) == parent_uid:
		return true
	var next := _duplicate_shape_groups()
	next[index]["parent_uid"] = parent_uid
	_commit_shape_groups(next, next_shape_group_uid)
	return true


## A shape layer belongs to at most one logical group. Removing it from every other
## group first keeps the saved payload single-membership and unambiguous.
func set_shape_layer_group(layer_uid: int, group_uid: int) -> bool:
	if shape_layer_index(layer_uid) < 0:
		return fail("Choose an existing shape layer.")
	if group_uid != 0 and shape_group_index(group_uid) < 0:
		return fail("Choose an existing shape-layer group or no group.")
	var next := _duplicate_shape_groups()
	for record: Dictionary in next:
		var members: Array = record.get("members", [])
		members.erase(layer_uid)
		record["members"] = members
	if group_uid != 0:
		var index := -1
		for i in next.size():
			if int(next[i].get("uid", 0)) == group_uid:
				index = i
				break
		if index < 0:
			return false
		var target: Array = next[index].get("members", [])
		target.append(layer_uid)
		next[index]["members"] = target
	_commit_shape_groups(next, next_shape_group_uid)
	return true


## Solo is transient editor state: it never enters BZMAG and never changes export.
func set_shape_solo(uid: int) -> bool:
	if uid != 0 and shape_layer_index(uid) < 0:
		return fail("Choose an existing shape layer to solo.")
	if shape_solo_uid == uid:
		return true
	shape_solo_uid = uid
	shape_layers_changed.emit()
	return true


func read_shape_groups(raw_groups: Variant, raw_next_uid: Variant) -> bool:
	var groups: Array[Dictionary] = []
	var max_uid := 0
	if raw_groups != null:
		if not raw_groups is Array or (raw_groups as Array).size() > MAX_SHAPE_GROUPS:
			return fail("Invalid project shape-layer groups.")
		var seen_uids := {}
		var seen_layers := {}
		for item in (raw_groups as Array):
			if not item is Dictionary:
				return fail("Invalid project shape-layer group record.")
			var record: Dictionary = item
			var raw_uid: Variant = record.get("uid")
			if not (raw_uid is int or raw_uid is float) or not is_finite(float(raw_uid)):
				return fail("Invalid project shape-layer group identity.")
			var uid_number := float(raw_uid)
			if uid_number <= 0.0 or uid_number != floorf(uid_number) or uid_number > 2147483647.0 or seen_uids.has(int(uid_number)):
				return fail("Invalid project shape-layer group identity.")
			var uid := int(uid_number)
			seen_uids[uid] = true
			max_uid = maxi(max_uid, uid)
			var name := String(record.get("name", ""))
			if not valid_shape_group_name(name):
				return fail("Invalid project shape-layer group name.")
			var raw_parent: Variant = record.get("parent_uid", 0)
			if not (raw_parent is int or raw_parent is float) or not is_finite(float(raw_parent)):
				return fail("Invalid project shape-layer group parent.")
			var parent_uid := int(float(raw_parent))
			if parent_uid < 0 or parent_uid == uid:
				return fail("Invalid project shape-layer group parent.")
			var members: Array[int] = []
			var raw_members: Variant = record.get("members", [])
			if not raw_members is Array:
				return fail("Invalid project shape-layer group members.")
			for value in (raw_members as Array):
				if not (value is int or value is float) or not is_finite(float(value)):
					return fail("Invalid project shape-layer group member.")
				var layer_uid := int(float(value))
				if float(layer_uid) != float(value) or shape_layer_index(layer_uid) < 0 or seen_layers.has(layer_uid):
					return fail("Invalid or duplicate project shape-layer group member.")
				seen_layers[layer_uid] = true
				members.append(layer_uid)
			groups.append({"uid": uid, "name": name.strip_edges(), "parent_uid": parent_uid, "members": members})
		for record: Dictionary in groups:
			var parent_uid := int(record.get("parent_uid", 0))
			if parent_uid != 0 and not seen_uids.has(parent_uid):
				return fail("Project shape-layer group references a missing parent.")
			if not _shape_group_cycle_free(groups, int(record.get("uid", 0)), parent_uid):
				return fail("Project shape-layer group parent graph contains a cycle.")
	var next_uid := max_uid + 1
	if raw_next_uid != null and (raw_next_uid is int or raw_next_uid is float) and is_finite(float(raw_next_uid)):
		var candidate := int(float(raw_next_uid))
		if candidate <= 0 or float(candidate) != float(raw_next_uid):
			return fail("Invalid project next shape-layer group identity.")
		next_uid = maxi(next_uid, candidate)
	shape_groups = groups
	next_shape_group_uid = next_uid
	return true


func bake_sculpt_layers() -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before baking sculpt layers.")
	if not has_preview() or sculpt_layers.is_empty():
		return fail("Preview an active sculpt layer before baking.")
	if preview_owner != "sculpt":
		return fail("This preview belongs to another tool. Compose a Sculpt Preview before Sculpt Bake.")
	if preview_source_revision != document_id_source_revision():
		return fail("The project changed since the Sculpt Preview. Recompose before Sculpt Bake.")
	if preview_sculpt_revision != sculpt_revision:
		return fail("Sculpt layers changed since the preview. Recompose before Sculpt Bake.")
	if sculpt_solo_uid != 0:
		return fail("Exit Solo before baking: Bake consumes every layer, but the solo preview contains only one.")
	var heights := preview_after.duplicate()
	var history := {"before": preview_before.duplicate(), "after": heights, "materials": {}}
	for layer: int in package.terrain.material_previews:
		var previous := {}
		for index: int in package.terrain.material_previews[layer]:
			previous[index] = package.terrain.committed_material_value(layer, index)
		history["materials"][layer] = {"before": previous, "after": package.terrain.material_previews[layer].duplicate()}
	var baked_layers := _sculpt_snapshot()
	history["sculpt_before"] = baked_layers
	history["sculpt_after"] = []
	clear_preview()
	apply(heights)
	for layer: int in history["materials"]:
		refresh_materials(layer, history["materials"][layer]["after"])
	push_history(history)
	_apply_sculpt_layers([], -1)
	return true


func begin_stroke(layer := Terrain.Layer.HEIGHT) -> bool:
	if has_active_edit_gesture():
		return fail("Finish the current edit before painting terrain.")
	# Gray View and empty non-destructive compositions own the surface while
	# has_preview() is false, so native admission reads the logical context.
	if has_active_preview_context():
		return fail("Clear the terrain preview before painting terrain.")
	stroke_active = true
	stroke_layer = layer
	stroke = {}
	stroke_weights = {}
	stroke_exact = {}
	stroke_tick = 0
	return true


func dab(point: Vector2, radius_m: float, amount: float, mode := Brush.OFFSET, shape := BrushShape.BELL, pressure := 1.0, accumulate := false) -> void:
	if not stroke_active or stroke_layer != Terrain.Layer.HEIGHT or not is_finite(amount):
		return
	var terrain := package.terrain
	var radius := radius_m / terrain.SPACING
	var region := brush_region(point, radius_m)
	if not region.has_area():
		return
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var touched := false
	if accumulate:
		stroke_tick += 1
		var p := clampf(pressure, 0.0, 1.0)
		var smooth_updates: Array = []
		for z in range(region.position.y, region.end.y):
			for x in range(region.position.x, region.end.x):
				var weight := brush_weight(point - Vector2(x, z), radius, shape)
				if weight <= 0.0:
					continue
				if mode == Brush.SPRAY and hash(Vector3i(x, z, stroke_tick)) % 5 > 1:
					continue
				var index := z * terrain.dimensions.x + x
				var old := terrain.heights[index]
				var start: float = stroke.get(index, old)
				var current_exact: float = stroke_exact.get(index, old)
				var next_exact := current_exact
				match mode:
					Brush.OFFSET:
						next_exact = clampf(current_exact + amount * p * weight, -limit, limit)
					Brush.SMOOTH:
						var avg := neighborhood_average_current(Vector2i(x, z), terrain.dimensions)
						next_exact = lerpf(current_exact, avg, clampf(amount / 100.0, 0.0, 1.0) * p * weight)
					Brush.FLATTEN, Brush.SPRAY:
						var clamped_goal := clampf(amount, -limit, limit)
						next_exact = lerpf(current_exact, clamped_goal, p * weight)
						if absf(clamped_goal - next_exact) < package.granularity * 0.5:
							next_exact = clamped_goal
				if not is_finite(next_exact):
					continue
				var target := snappedf(next_exact, package.granularity)
				if not is_finite(target) or absf(target) > limit:
					continue
				if mode == Brush.SMOOTH:
					smooth_updates.append([index, start, next_exact, target, old])
				else:
					stroke_exact[index] = next_exact
					if target != old:
						stroke[index] = start
						set_height(index, target)
						touched = true
		if mode == Brush.SMOOTH:
			for item: Array in smooth_updates:
				var idx: int = item[0]
				var st: float = item[1]
				var exact_val: float = item[2]
				var tgt: float = item[3]
				var prev: float = item[4]
				stroke_exact[idx] = exact_val
				if tgt != prev:
					stroke[idx] = st
					set_height(idx, tgt)
					touched = true
		if touched:
			terrain_changed.emit(region)
		return
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var weight := brush_weight(point - Vector2(x, z), radius, shape)
			if weight <= 0.0:
				continue
			var index := z * terrain.dimensions.x + x
			if mode == Brush.SPRAY and hash(Vector2i(x, z)) % 5 > 1:
				continue
			var old := terrain.heights[index]
			var start: float = stroke.get(index, old)
			if weight <= stroke_weights.get(index, 0.0):
				continue
			var requested := start + amount
			match mode:
				Brush.SMOOTH:
					requested = lerpf(start, neighborhood_average(Vector2i(x, z), terrain.dimensions), clampf(amount / 100.0, 0, 1))
				Brush.FLATTEN, Brush.SPRAY:
					requested = amount
			requested = lerpf(start, requested, clampf(pressure, 0, 1))
			if requested == start:
				continue
			var target := snappedf(lerpf(start, requested, weight), package.granularity)
			if not is_finite(target) or absf(target) > limit:
				continue
			if (requested > start and target <= old) or (requested < start and target >= old):
				continue
			stroke[index] = start
			stroke_weights[index] = weight
			stroke_exact[index] = target
			set_height(index, target)
			touched = true
	if touched:
		terrain_changed.emit(region)


func brush_region(point: Vector2, radius_m: float) -> Rect2i:
	if not point.is_finite() or not is_finite(radius_m) or radius_m <= 0.0 or radius_m > 256.0:
		return Rect2i()
	var radius := radius_m / Terrain.SPACING
	var low := Vector2i(floori(point.x - radius), floori(point.y - radius)).max(Vector2i.ZERO)
	var high := Vector2i(ceili(point.x + radius), ceili(point.y + radius)).min(package.terrain.dimensions - Vector2i.ONE)
	return Rect2i(low, high - low + Vector2i.ONE)


func brush_weight(offset: Vector2, radius: float, shape: int) -> float:
	var distance := maxf(absf(offset.x), absf(offset.y)) if shape == BrushShape.SQUARE else offset.length()
	var influence := 1.0 - distance / radius
	if influence <= 0.0:
		return 0.0
	if shape == BrushShape.SQUARE or shape == BrushShape.CIRCLE:
		return 1.0
	return influence if shape == BrushShape.CONE else smoothstep(0.0, 1.0, influence)


func _color_dist_sq(a: Color, b: Color) -> float:
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	return dr * dr + dg * dg + db * db


func dab_material(point: Vector2, radius_m: float, value: int, shape: int, pressure: float, lane := 0, accumulate := false) -> void:
	var weights := stroke_layer >= 2 and stroke_layer <= 4
	if not stroke_active or (stroke_layer not in [Terrain.Layer.COLOR, Terrain.Layer.TILES] and not weights) or not is_finite(pressure):
		return
	var tiles := stroke_layer == Terrain.Layer.TILES
	if value < 0 or value > (15 if tiles else (255 if weights else 0xffffff)) or lane not in [0, 1, 2, 3]:
		return
	var region := brush_region(point, radius_m)
	if not region.has_area():
		return
	var terrain := package.terrain
	var radius := radius_m / Terrain.SPACING
	var target_col := Color.BLACK if tiles else Terrain.word_color(value)
	var p := clampf(pressure, 0.0, 1.0)
	var changes := {}
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var weight := brush_weight(point - Vector2(x, z), radius, shape)
			if weight <= 0:
				continue
			var index := terrain.block_at(Vector2i(x, z)) if tiles else z * terrain.dimensions.x + x
			if changes.has(index):
				continue
			if not accumulate and weight <= stroke_weights.get(index, 0.0):
				continue
			var current := terrain.material_value(stroke_layer, index)
			var start: int = stroke.get(index, current)
			var paint: int
			if tiles:
				var shift := lane * 4
				paint = (start & ~(15 << shift)) | (value << shift)
			elif weights:
				# Coverage lanes are per-sample alpha bytes. A dab moves the
				# sample toward the requested coverage by the brush weight, and an
				# accumulating stroke re-reads its own exact progress so repeated
				# dabs never compound from the stale committed value.
				var current_weight := float(stroke_exact.get(index, current))
				var base_weight := current_weight if accumulate else float(start)
				var next_weight := lerpf(base_weight, float(value), weight * p)
				if not accumulate:
					if stroke_exact.has(index) and absf(next_weight - float(value)) >= absf(current_weight - float(value)):
						continue
					stroke_exact[index] = next_weight
				else:
					if absf(next_weight - float(value)) < 0.5:
						next_weight = float(value)
					stroke_exact[index] = next_weight
				paint = clampi(roundi(next_weight), 0, 255)
			else:
				var current_col: Color = stroke_exact.get(index, Terrain.word_color(current))
				var next_col: Color
				if accumulate:
					next_col = current_col.lerp(target_col, clampf(weight * p, 0.0, 1.0))
					if _color_dist_sq(next_col, target_col) < 0.00001:
						next_col = target_col
					stroke_exact[index] = next_col
				else:
					next_col = Terrain.word_color(start).lerp(target_col, weight * p)
					if stroke_exact.has(index) and _color_dist_sq(next_col, target_col) >= _color_dist_sq(current_col, target_col):
						continue
					stroke_exact[index] = next_col
				paint = Terrain.rgb_word(next_col)
			if paint != current:
				stroke[index] = start
				if not accumulate:
					stroke_weights[index] = weight
				changes[index] = paint
	apply_materials(stroke_layer, changes)


func apply_materials(layer: int, values: Dictionary) -> void:
	for index: int in values:
		package.terrain.set_material(layer, index, values[index])
	refresh_materials(layer, values)


func refresh_materials(layer: int, values: Dictionary) -> void:
	if values.is_empty():
		return
	var terrain := package.terrain
	var low := terrain.dimensions
	var high := Vector2i.ZERO
	var extent := Vector2i.ONE * (Terrain.BLOCK if layer == Terrain.Layer.TILES else 1)
	for index: int in values:
		var point := terrain.block_origin(index) if layer == Terrain.Layer.TILES else terrain.sample_at(index)
		low = low.min(point)
		high = high.max(point + extent)
	materials_changed.emit(Rect2i(low, high - low), layer)


func read_material_edits(saved: Variant, layer: int) -> bool:
	var terrain := package.terrain
	var limit := terrain.block_offsets.size() - 1 if layer == Terrain.Layer.TILES else terrain.heights.size()
	var max_value := 0xffff if layer == Terrain.Layer.TILES else (255 if layer >= 2 and layer <= 4 else 0xffffff)
	if not saved is Dictionary or saved.size() > limit:
		return fail("Invalid project material edits.")
	for key: String in saved:
		var index := key.to_int()
		var value: Variant = saved[key]
		if str(index) != key or index < 0 or index >= limit or not valid_native_integer(value) or value > max_value:
			return fail("Invalid project terrain material value.")
		terrain.set_material(layer, index, int(value))
	return true


func read_weight_edits(saved: Variant) -> bool:
	if not saved is Dictionary:
		return fail("Invalid project blending-weight edits.")
	for raw_layer in saved:
		var layer := String(raw_layer).to_int()
		if String(raw_layer) != str(layer) or layer < 2 or layer > 4:
			return fail("Invalid project blending-weight layer.")
		if not read_material_edits(saved[raw_layer], layer):
			return false
	return true


func neighborhood_average(point: Vector2i, size: Vector2i) -> float:
	var sum := 0.0
	var count := 0
	for z in range(maxi(0, point.y - 1), mini(size.y, point.y + 2)):
		for x in range(maxi(0, point.x - 1), mini(size.x, point.x + 2)):
			var index := z * size.x + x
			sum += stroke.get(index, package.terrain.heights[index])
			count += 1
	return sum / count


func neighborhood_average_current(point: Vector2i, size: Vector2i) -> float:
	var sum := 0.0
	var count := 0
	for z in range(maxi(0, point.y - 1), mini(size.y, point.y + 2)):
		for x in range(maxi(0, point.x - 1), mini(size.x, point.x + 2)):
			var index := z * size.x + x
			sum += float(stroke_exact.get(index, package.terrain.heights[index]))
			count += 1
	return sum / count


func end_stroke() -> void:
	if not stroke_active:
		return
	stroke_active = false
	stroke_exact = {}
	stroke_weights = {}
	stroke_tick = 0
	if stroke.is_empty():
		return
	var after := {}
	for index: int in stroke:
		after[index] = package.terrain.heights[index] if stroke_layer == Terrain.Layer.HEIGHT else package.terrain.material_value(stroke_layer, index)
	if stroke_layer == Terrain.Layer.HEIGHT:
		record_change(stroke, after)
	else:
		push_history({"material": stroke_layer, "before": stroke, "after": after})
	stroke = {}


## Abort an in-flight native terrain/material stroke and restore the values the
## gesture started from. Cancelling is not an edit: it must never create history.
func cancel_stroke() -> void:
	if not stroke_active:
		return
	var layer := stroke_layer
	var restore: Dictionary = stroke.duplicate()
	stroke_active = false
	stroke = {}
	stroke_exact = {}
	stroke_weights = {}
	stroke_tick = 0
	if restore.is_empty():
		return
	if layer == Terrain.Layer.HEIGHT:
		var terrain := package.terrain
		var low := terrain.dimensions
		var high := Vector2i.ZERO
		for index: int in restore:
			set_height(index, float(restore[index]))
			var point := terrain.sample_at(index)
			low = low.min(point)
			high = high.max(point + Vector2i.ONE)
		terrain_changed.emit(Rect2i(low, high - low))
	else:
		apply_materials(layer, restore)


## History navigation cannot happen under a foreign preview. Sculpt-owned
## previews are recomputed from the restored stack afterwards so the visible
## surface keeps matching export after undo/redo.
## History navigation cannot happen under a foreign preview. A sculpt-owned
## preview is cleared for the mutation and recomposed from the restored stack,
## so the visible surface keeps matching export after undo/redo.
func _prepare_history_preview() -> bool:
	if not has_preview() and not _color_composition_active and not _sculpt_composition_active and not _sculpt_live_preview and not _grayscale_mask_active:
		return true
	if _grayscale_mask_active and preview_owner == "mask_grayscale":
		terrain_color_preview_suspend()
		return true
	if _color_composition_active or preview_owner == "color" or _color_live_preview:
		if _color_live_preview:
			_clear_color_live_preview()
		terrain_color_preview_suspend()
		return true
	if preview_owner != "sculpt" and not _sculpt_live_preview and not _sculpt_composition_active:
		# A node / shape / slope / vrv / layer preview cannot stay valid across a
		# history mutation. Clear it so Undo/Redo is never silently refused and
		# never leaves a stale preview over the restored state (NS22 Wave E).
		clear_preview()
		return true
	if _sculpt_live_preview:
		_clear_sculpt_live_preview()
	else:
		clear_preview()
	return true


func terrain_color_preview_suspend() -> void:
	if package == null:
		return
	var terrain := package.terrain
	if not terrain.material_previews.has(Terrain.Layer.COLOR):
		return
	var changes: Dictionary = terrain.material_previews[Terrain.Layer.COLOR]
	terrain.material_previews.erase(Terrain.Layer.COLOR)
	refresh_materials(Terrain.Layer.COLOR, changes)


func _restore_history_preview(was_sculpt: bool, was_color: bool = false) -> bool:
	if was_color and not color_layers.is_empty():
		return color_preview()
	if was_sculpt and not sculpt_layers.is_empty():
		var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
		var values := Sculpt.compose(base_heights, sculpt_layers, limit, edits)
		if values.is_empty():
			_mark_empty_sculpt_composition()
			return true
		return show_preview(values, {}, "sculpt")
	return false


func undo() -> void:
	if has_active_edit_gesture() or undo_stack.is_empty():
		return
	if not HistoryClassifier.is_known(undo_stack[undo_stack.size() - 1]):
		fail("Unsupported history transaction payload.")
		return
	var gray_domain := mask_grayscale_domain()
	var was_sculpt := _sculpt_composition_active or _sculpt_live_preview or (has_preview() and preview_owner == "sculpt")
	var was_color := _color_composition_active or _color_live_preview
	var was_visible := was_sculpt and (has_preview() or _sculpt_composition_active)
	if not _prepare_history_preview():
		return
	var change: Dictionary = undo_stack.pop_back()
	apply_history(change, "before")
	redo_stack.append(change)
	if not gray_domain.is_empty():
		if show_mask_grayscale(gray_domain):
			return
		# The step removed the mask Gray View was displaying. Releasing the stale
		# overlay recomposes the committed visualization from current layer data.
		exit_mask_grayscale()
		return
	if was_visible:
		_restore_history_preview(was_sculpt, was_color)
	else:
		_restore_history_preview(false, was_color)


func redo() -> void:
	if has_active_edit_gesture() or redo_stack.is_empty():
		return
	if not HistoryClassifier.is_known(redo_stack[redo_stack.size() - 1]):
		fail("Unsupported history transaction payload.")
		return
	var gray_domain := mask_grayscale_domain()
	var was_sculpt := _sculpt_composition_active or _sculpt_live_preview or (has_preview() and preview_owner == "sculpt")
	var was_color := _color_composition_active or _color_live_preview
	var was_visible := was_sculpt and (has_preview() or _sculpt_composition_active)
	if not _prepare_history_preview():
		return
	var change: Dictionary = redo_stack.pop_back()
	apply_history(change, "after")
	undo_stack.append(change)
	if not gray_domain.is_empty():
		if show_mask_grayscale(gray_domain):
			return
		# Same fallback as undo(): never leave a ghost overlay for a mask the
		# restored stack no longer contains.
		exit_mask_grayscale()
		return
	if was_visible:
		_restore_history_preview(was_sculpt, was_color)
	else:
		_restore_history_preview(false, was_color)


func record_change(before: Dictionary, after: Dictionary) -> void:
	push_history({"before": before, "after": after})


func push_history(change: Dictionary) -> void:
	edit_revision += 1
	undo_stack.append(change)
	if undo_stack.size() > HISTORY_LIMIT:
		undo_stack.pop_front()
	redo_stack.clear()
	# Read-only layer-local history index: the authoritative journal stays the global
	# chronological stack; this is a derived annotation for filtering and for the
	# dependency-checked local reversal below. Shape-layer payloads are kept here so a
	# reversal can be computed even after the global stack drops the entry.
	var entry := {
		"id": _history_next_id,
		"domain": _history_domain(change),
		"layer_uid": _history_layer_uid(change),
		"revision": edit_revision,
	}
	if change.has("shape_layers"):
		var shape_payload: Dictionary = change["shape_layers"]
		entry["before"] = (shape_payload.get("before", []) as Array).duplicate(true)
		entry["after"] = (shape_payload.get("after", []) as Array).duplicate(true)
	elif change.has("shape_before") and change.has("shape_after"):
		entry["before"] = (change["shape_before"] as Array).duplicate(true)
		entry["after"] = (change["shape_after"] as Array).duplicate(true)
	elif change.has("shader_layers"):
		var shader_payload: Dictionary = change["shader_layers"]
		entry["before"] = (shader_payload.get("before", []) as Array).duplicate(true)
		entry["after"] = (shader_payload.get("after", []) as Array).duplicate(true)
	elif change.has("sculpt") and change.get("before", null) is Array and change.get("after", null) is Array:
		entry["before"] = (change["before"] as Array).duplicate(true)
		entry["after"] = (change["after"] as Array).duplicate(true)
	elif change.has("color") and change.get("before", null) is Array and change.get("after", null) is Array:
		entry["before"] = (change["before"] as Array).duplicate(true)
		entry["after"] = (change["after"] as Array).duplicate(true)
	elif change.has("object_groups"):
		var og_payload: Dictionary = change["object_groups"]
		entry["before"] = (og_payload.get("before", []) as Array).duplicate(true)
		entry["after"] = (og_payload.get("after", []) as Array).duplicate(true)
	elif change.has("shape_groups"):
		var sg_payload: Dictionary = change["shape_groups"]
		entry["before"] = (sg_payload.get("before", []) as Array).duplicate(true)
		entry["after"] = (sg_payload.get("after", []) as Array).duplicate(true)
	history_journal.append(entry)
	_history_next_id += 1
	while history_journal.size() > HISTORY_JOURNAL_LIMIT:
		history_journal.pop_front()


func _history_domain(change: Dictionary) -> String:
	return HistoryClassifier.domain(change)


func _history_layer_uid(change: Dictionary) -> int:
	return HistoryClassifier.layer_uid(change, self)

func _changed_layer_uids(before: Array, after: Array) -> Array[int]:
	var before_map := {}
	var after_map := {}
	for item in before:
		if item is Dictionary:
			before_map[int((item as Dictionary).get("uid", 0))] = item
	for item in after:
		if item is Dictionary:
			after_map[int((item as Dictionary).get("uid", 0))] = item
	var touched: Array[int] = []
	for uid: int in before_map:
		if not after_map.has(uid) or before_map[uid] != after_map[uid]:
			touched.append(uid)
	for uid: int in after_map:
		if not before_map.has(uid):
			touched.append(uid)
	return touched


## Newest-first read-only history entries, optionally filtered by domain and layer UID.
func history_for_layer(layer_uid: int = 0, domain: String = "", limit: int = 50) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in range(history_journal.size() - 1, -1, -1):
		var entry: Dictionary = history_journal[index]
		if not domain.is_empty() and String(entry.get("domain", "")) != domain:
			continue
		if layer_uid != 0 and int(entry.get("layer_uid", 0)) != layer_uid:
			continue
		result.append(entry.duplicate(true))
		if result.size() >= maxi(1, limit):
			break
	return result


func _shape_record_by_uid(list: Array, uid: int) -> Dictionary:
	for item in list:
		if item is Dictionary and int((item as Dictionary).get("uid", 0)) == uid:
			return (item as Dictionary).duplicate(true)
	return {}


func _shape_record_index(list: Array, uid: int) -> int:
	for index in list.size():
		var item: Variant = list[index]
		if item is Dictionary and int((item as Dictionary).get("uid", 0)) == uid:
			return index
	return -1


## Dependency-safe local reversal, first slice: shape-layer transactions only. The
## inverse is a compensating transaction at the current head — one normal global
## history entry — and is refused when a later transaction depends on the target
## layer or a later stack-wide change exists. History is never rewritten.
func can_revert_shape_history(entry_id: int) -> Dictionary:
	var index := -1
	for i in history_journal.size():
		if int(history_journal[i].get("id", -1)) == entry_id:
			index = i
			break
	if index < 0:
		return {"ok": false, "reason": "Unknown history entry."}
	var entry: Dictionary = history_journal[index]
	if String(entry.get("domain", "")) != "shape_layer":
		return {"ok": false, "reason": "Only shape-layer transactions support local reversal in this slice."}
	var uid := int(entry.get("layer_uid", 0))
	if uid <= 0:
		return {"ok": false, "reason": "This is a stack-wide shape change; use global Undo or duplicate it as a new layer."}
	if not entry.has("before") or not entry.has("after"):
		return {"ok": false, "reason": "This transaction has no stored shape-layer payload."}
	for i in range(index + 1, history_journal.size()):
		var later: Dictionary = history_journal[i]
		if String(later.get("domain", "")) != "shape_layer":
			continue
		var later_uid := int(later.get("layer_uid", 0))
		if later_uid == uid or later_uid == 0:
			return {"ok": false, "reason": "A later shape-layer transaction depends on this change (#%d). Use global Undo." % int(later.get("id", 0))}
	var before_record := _shape_record_by_uid(entry["before"] as Array, uid)
	var after_record := _shape_record_by_uid(entry["after"] as Array, uid)
	if before_record.is_empty() and after_record.is_empty():
		return {"ok": false, "reason": "This transaction does not identify one layer."}
	var current := shape_layer_by_uid(uid)
	if before_record.is_empty() and current.is_empty():
		return {"ok": true, "reason": "already applied"}
	if not before_record.is_empty() and current == before_record:
		return {"ok": true, "reason": "already applied"}
	return {"ok": true, "reason": ""}


func revert_shape_history(entry_id: int) -> bool:
	var verdict := can_revert_shape_history(entry_id)
	if not bool(verdict.get("ok", false)):
		return fail(String(verdict.get("reason", "This history entry cannot be reverted locally.")))
	if String(verdict.get("reason", "")) == "already applied":
		return true
	var entry := {}
	for item: Dictionary in history_journal:
		if int(item.get("id", -1)) == entry_id:
			entry = item
			break
	if entry.is_empty():
		return fail("Unknown history entry.")
	var uid := int(entry.get("layer_uid", 0))
	var before: Array = entry.get("before", [])
	var after: Array = entry.get("after", [])
	var before_record := _shape_record_by_uid(before, uid)
	var next := _shape_snapshot()
	var current_index := shape_layer_index(uid)
	if before_record.is_empty():
		# The target added this layer; the inverse removes exactly that record.
		if current_index >= 0:
			next.remove_at(current_index)
	else:
		var restored := ShapeLayers.normalize(before_record)
		if current_index >= 0:
			next[current_index] = restored
		else:
			var insert_at := _shape_record_index(before, uid)
			next.insert(clampi(insert_at, 0, next.size()), restored)
	var error := ShapeLayers.validate_stack(next)
	if not error.is_empty():
		return fail(error)
	_commit_shape_layers(next, next_shape_uid)
	return true


## Generalized cross-domain dependency-safe local reversal (W8.5: R22).
## Supports shape_layer, shader_layer, sculpt_layer, color_layer, and layer_group.
## Always creates a compensating head transaction; refuses conservatively whenever
## a later transaction on the same domain/layer or a stack-wide edit depends on it.
func can_revert_history(entry_id: int) -> Dictionary:
	var index := -1
	for i in history_journal.size():
		if int(history_journal[i].get("id", -1)) == entry_id:
			index = i
			break
	if index < 0:
		return {"ok": false, "reason": "Unknown history entry."}
	var entry: Dictionary = history_journal[index]
	var dom := String(entry.get("domain", ""))
	if dom == "shape_layer":
		return can_revert_shape_history(entry_id)
	if not (dom in ["shader_layer", "sculpt_layer", "color_layer", "layer_group", "shape_group"]):
		return {"ok": false, "reason": "Domain '%s' requires global Undo." % dom}
	var uid := int(entry.get("layer_uid", 0))
	if uid <= 0:
		return {"ok": false, "reason": "This is a stack-wide %s change; use global Undo." % dom}
	if not entry.has("before") or not entry.has("after"):
		return {"ok": false, "reason": "This transaction has no stored reversal payload."}
	for i in range(index + 1, history_journal.size()):
		var later: Dictionary = history_journal[i]
		if String(later.get("domain", "")) != dom:
			continue
		var later_uid := int(later.get("layer_uid", 0))
		if later_uid == uid or later_uid == 0:
			return {"ok": false, "reason": "A later %s transaction depends on this change (#%d). Use global Undo." % [dom, int(later.get("id", 0))]}
	var before_rec := _shape_record_by_uid(entry["before"] as Array, uid)
	var after_rec := _shape_record_by_uid(entry["after"] as Array, uid)
	if before_rec.is_empty() and after_rec.is_empty():
		return {"ok": false, "reason": "This transaction does not identify one layer."}
	var current_stack: Array = []
	match dom:
		"shader_layer":
			current_stack = shader_layers
		"sculpt_layer":
			current_stack = sculpt_layers
		"color_layer":
			current_stack = color_layers
		"layer_group":
			current_stack = object_groups
		"shape_group":
			current_stack = shape_groups
	var cur := _shape_record_by_uid(current_stack, uid)
	if before_rec.is_empty() and cur.is_empty():
		return {"ok": true, "reason": "already applied"}
	if not before_rec.is_empty() and cur == before_rec:
		return {"ok": true, "reason": "already applied"}
	return {"ok": true, "reason": ""}


func revert_history_entry(entry_id: int) -> bool:
	var verdict := can_revert_history(entry_id)
	if not bool(verdict.get("ok", false)):
		return fail(String(verdict.get("reason", "This history entry cannot be reverted locally.")))
	if String(verdict.get("reason", "")) == "already applied":
		return true
	var entry := {}
	for item: Dictionary in history_journal:
		if int(item.get("id", -1)) == entry_id:
			entry = item
			break
	if entry.is_empty():
		return fail("Unknown history entry.")
	var dom := String(entry.get("domain", ""))
	if dom == "shape_layer":
		return revert_shape_history(entry_id)
	var uid := int(entry.get("layer_uid", 0))
	var before: Array = entry.get("before", [])
	var before_rec := _shape_record_by_uid(before, uid)
	var insert_at := _shape_record_index(before, uid)
	match dom:
		"shader_layer":
			var next := _shader_snapshot()
			var cur_i := shader_layer_index(uid)
			if before_rec.is_empty():
				if cur_i >= 0:
					next.remove_at(cur_i)
			elif cur_i >= 0:
				next[cur_i] = before_rec.duplicate(true)
			else:
				next.insert(clampi(insert_at, 0, next.size()), before_rec.duplicate(true))
			_commit_shader_layers(next, next_shader_uid)
			return true
		"sculpt_layer":
			var next := _sculpt_snapshot()
			var cur_i := sculpt_index_by_uid(uid)
			if before_rec.is_empty():
				if cur_i >= 0:
					next.remove_at(cur_i)
			elif cur_i >= 0:
				next[cur_i] = Sculpt.normalize(before_rec)
			else:
				next.insert(clampi(insert_at, 0, next.size()), Sculpt.normalize(before_rec))
			var next_active := active_sculpt_uid
			if next.is_empty():
				next_active = -1
			elif sculpt_index_by_uid(next_active) < 0:
				next_active = int((next[0] as Dictionary)["uid"])
			return _commit_sculpt_layers(next, next_active)
		"color_layer":
			var next := _color_snapshot()
			var cur_i := color_index_by_uid(uid)
			if before_rec.is_empty():
				if cur_i >= 0:
					next.remove_at(cur_i)
			elif cur_i >= 0:
				next[cur_i] = ColorLayers.normalize(before_rec)
			else:
				next.insert(clampi(insert_at, 0, next.size()), ColorLayers.normalize(before_rec))
			var next_active := active_color_uid
			if next.is_empty():
				next_active = -1
			elif color_index_by_uid(next_active) < 0:
				next_active = int((next[0] as Dictionary)["uid"])
			return _commit_color_layers(next, next_active)
		"layer_group":
			var next := _duplicate_object_groups()
			var cur_i := object_group_index(uid)
			if before_rec.is_empty():
				if cur_i >= 0:
					next.remove_at(cur_i)
			elif cur_i >= 0:
				next[cur_i] = before_rec.duplicate(true)
			else:
				next.insert(clampi(insert_at, 0, next.size()), before_rec.duplicate(true))
			_commit_object_groups(next, next_group_uid)
			return true
		"shape_group":
			var next_groups := _duplicate_shape_groups()
			var cur_group_i := shape_group_index(uid)
			if before_rec.is_empty():
				if cur_group_i >= 0:
					next_groups.remove_at(cur_group_i)
			elif cur_group_i >= 0:
				next_groups[cur_group_i] = before_rec.duplicate(true)
			else:
				next_groups.insert(clampi(insert_at, 0, next_groups.size()), before_rec.duplicate(true))
			_commit_shape_groups(next_groups, next_shape_group_uid)
			return true
	return fail("Unsupported reversal domain.")


func apply_history(change: Dictionary, direction: String) -> void:
	if not HistoryClassifier.is_known(change):
		fail("Unsupported history transaction payload.")
		return
	edit_revision += 1
	if change.has("merge_state"):
		apply_merge_state(change["merge_state"], direction)
	elif change.has("path"):
		set_path_edit(change["path"], change[direction])
	elif change.has("path_batch"):
		var batch: Array = change["path_batch"]
		var ordered := batch.duplicate()
		if direction == "before":
			ordered.reverse()
		for item: Dictionary in ordered:
			set_path_edit_silent(int(item["index"]), item[direction])
		paths_changed.emit()
	elif change.has("object"):
		apply_object_transform(change["object"], change[direction])
	elif change.has("object_batch"):
		var obj_batch: Array = change["object_batch"]
		var ordered_objs := obj_batch.duplicate()
		if direction == "before":
			ordered_objs.reverse()
		for item: Dictionary in ordered_objs:
			apply_object_transform(item["key"], item[direction])
	elif change.has("object_groups"):
		var group_payload: Dictionary = change["object_groups"]
		var restored_groups: Array = group_payload.get(direction, [])
		object_groups.clear()
		for entry: Dictionary in restored_groups:
			object_groups.append((entry as Dictionary).duplicate(true))
		if group_payload.has("uid_" + direction):
			next_group_uid = int(group_payload["uid_" + direction])
		object_groups_changed.emit()
	elif change.has("shape_layers"):
		var shape_payload: Dictionary = change["shape_layers"]
		_apply_shape_layers(shape_payload.get(direction, []))
		if shape_payload.has("uid_" + direction):
			next_shape_uid = int(shape_payload["uid_" + direction])
	elif change.has("shader_layers"):
		var shader_payload: Dictionary = change["shader_layers"]
		_apply_shader_layers(shader_payload.get(direction, []))
		if shader_payload.has("uid_" + direction):
			next_shader_uid = int(shader_payload["uid_" + direction])
	elif change.has("shape_groups"):
		var group_payload: Dictionary = change["shape_groups"]
		shape_groups.clear()
		for entry: Dictionary in group_payload.get(direction, []):
			shape_groups.append((entry as Dictionary).duplicate(true))
		if group_payload.has("uid_" + direction):
			next_shape_group_uid = int(group_payload["uid_" + direction])
		shape_layers_changed.emit()
	elif change.has("object_label"):
		apply_object_label(change["object_label"], String(change[direction]))
	elif change.has("object_add") or change.has("object_add_removed"):
		var addition: Dictionary = change["object_add"] if change.has("object_add") else change["object_add_removed"]
		var restore := (change.has("object_add") and direction == "after") or (change.has("object_add_removed") and direction == "before")
		if restore:
			while object_additions.size() < change["slot"]:
				object_additions.append({})
			object_additions.insert(mini(int(change["slot"]), object_additions.size()), addition)
		else:
			for slot in range(object_additions.size() - 1, -1, -1):
				if object_additions[slot] and int(object_additions[slot].get("id", -1)) == int(addition["id"]):
					object_additions.remove_at(slot)
		objects_changed.emit()
	elif change.has("object_remove"):
		var base := int(change["object_remove"])
		if direction == "after":
			object_removals[base] = true
		else:
			object_removals.erase(base)
		_invalidate_object_views()
		objects_changed.emit()
	elif change.has("material"):
		apply_materials(change["material"], change[direction])
	elif change.has("water"):
		var layer := int(change["water"])
		for block: int in change[direction]:
			set_water_cover(layer, block, change[direction][block])
		water_changed.emit()
	elif change.has("water_height"):
		set_water_height_internal(int(change["water_height"]), float(change[direction]))
		water_changed.emit()
	elif change.has("target_profile"):
		_apply_target_profile(change[direction])
	elif change.has("mission_dll"):
		_apply_mission_dll(change[direction])
	elif change.has("environment"):
		_apply_environment_edits(change[direction])
	elif change.has("tile_textures"):
		_apply_tile_texture_edits(change[direction])
	elif change.has("profile_conversion"):
		_apply_profile_conversion(change[direction])
	elif change.has("layers"):
		if has_preview():
			clear_preview()
		var uid_key := "uids_before" if direction == "before" else "uids_after"
		var focus_key := "focus_before" if direction == "before" else "focus_after"
		_apply_procedural_layers(change[direction] as Array, _to_int_array(change.get(uid_key, [])), int(change.get(focus_key, -1)))
		if change.has("next_uid_before"):
			var next_key := "next_uid_before" if direction == "before" else "next_uid_after"
			next_layer_id = int(change[next_key])
	elif change.has("sculpt"):
		var active_key := "active_before" if direction == "before" else "active_after"
		_apply_sculpt_layers(change[direction] as Array, int(change.get(active_key, -1)))
		if change.has("next_uid_before"):
			var uid_key := "next_uid_before" if direction == "before" else "next_uid_after"
			next_sculpt_uid = int(change[uid_key])
	elif change.has("color"):
		var active_key := "active_before" if direction == "before" else "active_after"
		_apply_color_layers(change[direction] as Array, int(change.get(active_key, -1)))
		if change.has("next_uid_before"):
			var uid_key := "next_uid_before" if direction == "before" else "next_uid_after"
			next_color_uid = int(change[uid_key])
	else:
		var materials := {}
		for layer: int in change.get("materials", {}):
			materials[layer] = change["materials"][layer][direction]
		apply_channels(change[direction], materials)
		if change.has("sculpt_before") and change.has("sculpt_after"):
			var s_key := "sculpt_before" if direction == "before" else "sculpt_after"
			_apply_sculpt_layers(change[s_key] as Array, -1)
		if change.has("layers_before") and change.has("layers_after"):
			var l_key := "layers_before" if direction == "before" else "layers_after"
			var u_key := "uids_before" if direction == "before" else "uids_after"
			_apply_procedural_layers(change[l_key] as Array, _to_int_array(change.get(u_key, [])), -1)
			if change.has("next_uid_before"):
				var next_key := "next_uid_before" if direction == "before" else "next_uid_after"
				next_layer_id = int(change[next_key])
		if change.has("shape_before") and change.has("shape_after"):
			var sh_key := "shape_before" if direction == "before" else "shape_after"
			_apply_shape_layers(change[sh_key] as Array)
			if change.has("shape_uid_before") and change.has("shape_uid_after"):
				next_shape_uid = int(change["shape_uid_before"] if direction == "before" else change["shape_uid_after"])
		if change.has("shader_layers_before") and change.has("shader_layers_after"):
			var shl_key := "shader_layers_before" if direction == "before" else "shader_layers_after"
			_apply_shader_layers(change[shl_key] as Array)
			if change.has("shader_layers_uid_before") and change.has("shader_layers_uid_after"):
				next_shader_uid = int(change["shader_layers_uid_before"] if direction == "before" else change["shader_layers_uid_after"])


## Applies one side of a semantic merge transaction. The complete state is carried
## in the history entry, so Undo restores the exact pre-merge baseline identity and
## Redo restores the accepted external identity without re-reading either disk
## version. `direction` is "before" or "after"; edit_revision is owned by
## push_history / apply_history, never by this method.
func apply_merge_state(state: Dictionary, direction: String) -> void:
	if package == null:
		return
	var suffix := "before" if direction == "before" else "after"
	base_heights = (state["base_" + suffix] as PackedFloat32Array).duplicate()
	var restored_edits: Dictionary = state.get("edits_" + suffix, {})
	edits.clear()
	var heights := base_heights.duplicate()
	for raw_index in restored_edits:
		var index := int(raw_index)
		if index < 0 or index >= heights.size():
			continue
		var value := float(restored_edits[raw_index])
		if not is_finite(value):
			continue
		edits[index] = value
		heights[index] = value
	package.terrain.heights = heights
	package.terrain.original = state["original_" + suffix]
	package.terrain.block_offsets = state["offsets_" + suffix]
	var colour_key := "color_edits_" + suffix
	var colour_state := state.has(colour_key)
	if colour_state:
		var restored_colours: Dictionary = state[colour_key]
		package.terrain.color_edits.clear()
		for raw_index in restored_colours:
			var colour_index := int(raw_index)
			if colour_index < 0 or colour_index >= heights.size():
				continue
			package.terrain.color_edits[colour_index] = int(restored_colours[raw_index]) & 0xffffff
	var tile_key := "tile_edits_" + suffix
	var tile_state := state.has(tile_key)
	if tile_state:
		var restored_tiles: Dictionary = state[tile_key]
		package.terrain.tile_edits.clear()
		var block_count: int = maxi(package.terrain.block_offsets.size() - 1, 0)
		for raw_index in restored_tiles:
			var tile_block := int(raw_index)
			if tile_block < 0 or tile_block >= block_count:
				continue
			package.terrain.tile_edits[tile_block] = int(restored_tiles[raw_index]) & 0xffff
	var weight_key := "weight_edits_" + suffix
	var weight_state := state.has(weight_key)
	if weight_state:
		var restored_weights: Dictionary = state[weight_key]
		for raw_layer in [2, 3, 4]:
			var weight_layer := int(raw_layer)
			package.terrain.weight_edits[weight_layer].clear()
			var lane_edits: Variant = restored_weights.get(str(weight_layer), restored_weights.get(weight_layer, {}))
			if not lane_edits is Dictionary:
				continue
			for raw_index in lane_edits:
				var weight_index := int(raw_index)
				if weight_index < 0 or weight_index >= heights.size():
					continue
				package.terrain.weight_edits[weight_layer][weight_index] = int(lane_edits[raw_index]) & 255
	var object_key := "object_edits_" + suffix
	if state.has(object_key):
		object_edits = (state[object_key] as Dictionary).duplicate(true)
		object_removals = (state.get("object_removals_" + suffix, {}) as Dictionary).duplicate(true)
		var label_key := "object_label_edits_" + suffix
		if state.has(label_key):
			object_label_edits = (state[label_key] as Dictionary).duplicate(true)
		var odf_key := "object_odf_edits_" + suffix
		if state.has(odf_key):
			object_odf_edits = (state[odf_key] as Dictionary).duplicate(true)
		var addition_key := "object_additions_" + suffix
		if state.has(addition_key):
			object_additions.clear()
			for raw_addition in state[addition_key]:
				object_additions.append((raw_addition as Dictionary).duplicate(true))
		if state.has("object_table_" + suffix):
			package.objects.clear()
			for raw_entry in state["object_table_" + suffix]:
				package.objects.append(raw_entry)
			_invalidate_object_views()
		for raw_base in object_edits:
			var moved_view := view_for_base(int(raw_base))
			if moved_view >= 0:
				object_moved.emit(moved_view)
		objects_changed.emit()
	var path_key := "path_edits_" + suffix
	if state.has(path_key):
		path_edits = (state[path_key] as Dictionary).duplicate(true)
		if state.has("path_table_" + suffix):
			# The path table geometry (table_start/table_end and the record spans)
			# belongs to the BZN baseline this side adopted. Re-read it from the
			# captured member so export and re-import see the same table the merge
			# chose, instead of stale offsets from the previous baseline.
			var captured_members: Dictionary = state.get("captured_" + suffix, {})
			var captured_bzn: PackedByteArray = captured_members.get(package.bzn_name, PackedByteArray())
			if captured_bzn.is_empty() or not package.path_codec.read(captured_bzn, package.bzn_version):
				package.path_codec.paths.clear()
				for raw_entry in state["path_table_" + suffix]:
					package.path_codec.paths.append(raw_entry)
			# BznPaths.read() replaces its internal array, so re-link the package's
			# path view to the codec the document now uses.
			package.paths = package.path_codec.paths
	package.files = (state["files_" + suffix] as Dictionary).duplicate()
	package.original_members = (state["captured_" + suffix] as Dictionary).duplicate()
	var low := INF
	var high := -INF
	for value in heights:
		low = minf(low, value)
		high = maxf(high, value)
	package.terrain.min_height = low if is_finite(low) else 0.0
	package.terrain.max_height = high if is_finite(high) else 0.0
	terrain_changed.emit(Rect2i(Vector2i.ZERO, package.terrain.dimensions))
	if colour_state:
		materials_changed.emit(Rect2i(Vector2i.ZERO, package.terrain.dimensions), Terrain.Layer.COLOR)
	if tile_state:
		materials_changed.emit(Rect2i(Vector2i.ZERO, package.terrain.dimensions), Terrain.Layer.TILES)
	if weight_state:
		for raw_layer in [2, 3, 4]:
			materials_changed.emit(Rect2i(Vector2i.ZERO, package.terrain.dimensions), int(raw_layer))
	merge_state_changed.emit()


func path_at(index: int) -> Dictionary:
	if path_edits.has(index):
		return path_edits[index]
	return source_path_at(index)


func source_path_at(index: int) -> Dictionary:
	return package.paths[index] if index >= 0 and index < package.paths.size() else {}


func path_indices() -> Array[int]:
	var indices: Array[int] = []
	for index in package.paths.size():
		if not path_at(index).is_empty():
			indices.append(index)
	for index: int in path_edits:
		if index >= package.paths.size():
			indices.append(index)
	indices.sort()
	return indices


func edit_path(index: int, label: String, points: PackedVector2Array, kind: int) -> bool:
	if not _admit_document_mutation("editing paths"):
		return false
	var before := path_at(index)
	if before.is_empty():
		return fail("Select a supported native path.")
	var base := source_path_at(index)
	if not valid_path_fields(label, points, kind, base) or not unique_path_name(index, label):
		return false
	var updated := {"id": before["id"], "name": label, "points": points.duplicate(), "type": kind}
	if same_path_fields(updated, before):
		return true
	push_history({"path": index, "before": before, "after": updated})
	set_path_edit(index, updated)
	return true


func create_path(label: String, points: PackedVector2Array, kind: int) -> int:
	if not _admit_document_mutation("creating paths"):
		return -1
	if not package.path_codec.can_resize or path_indices().size() >= PathCodec.MAX_PATHS:
		fail("This native path table cannot accept another path.")
		return -1
	var index := package.paths.size()
	while path_edits.has(index):
		index += 1
	if not valid_path_fields(label, points, kind, {}) or not unique_path_name(index, label):
		return -1
	var ids := path_pointer_counts().duplicate()
	var id := 1
	for record in package.paths:
		id = maxi(id, int(record["id"]) + 1)
	if id > 4294967295:
		id = 1
	for slot in path_indices():
		ids[path_at(slot)["id"]] = true
	while ids.has(id):
		id = 1 if id == 4294967295 else id + 1
	var path := {"id": id, "name": label, "points": points.duplicate(), "type": kind}
	push_history({"path": index, "before": {}, "after": path})
	set_path_edit(index, path)
	return index


func remove_path(index: int) -> bool:
	if not _admit_document_mutation("removing paths"):
		return false
	var before := path_at(index)
	if before.is_empty() or not package.path_codec.can_resize:
		return fail("Select a path from a supported native path table.")
	if not can_remove_source_path(index):
		return false
	push_history({"path": index, "before": before, "after": {}})
	set_path_edit(index, {})
	return true


func path_pointer_counts() -> Dictionary:
	if native_path_ids.is_empty():
		native_path_ids = package.path_codec.pointer_counts(path_source_bytes())
	return native_path_ids


## The BZN bytes this document actually describes. A recovered document owns
## its baseline member; the live folder may be gone or may hold a different
## revision, and a guard that re-read the folder would evaluate bytes the
## edits never touched (an original folder that is gone made every removal
## appear referenced by nothing and every reference invisible).
func path_source_bytes() -> PackedByteArray:
	return BznText.binary(package.member_bytes(package.bzn_name))


func _member_reference_text(member: String) -> String:
	# The package owns the authoritative revision of every member: an embedded
	# baseline byte set for a recovered document, an observed byte set for the
	# opened package, and the live file only while its digest still matches.
	# Reading the folder here would bypass those.
	return package.member_reference_text(member)


## Companion names a reference scan must consider. A recovered document's
## `files` records only what its baseline embedded, so a live .lua/.aip beside
## the original folder would otherwise never be scanned and a rename could drop
## a mission reference the live document refuses to drop.
func _reference_companion_names() -> PackedStringArray:
	var names := PackedStringArray()
	for member: String in package.files:
		if member.get_extension().to_lower() in ["lua", "aip", "trn", "inf"] and not names.has(member):
			names.push_back(member)
	if package.is_baseline_mode():
		var handle := DirAccess.open(package.source_path.get_base_dir())
		if handle != null:
			for name in handle.get_files():
				if name.get_extension().to_lower() not in ["lua", "aip", "trn", "inf"]:
					continue
				if not names.has(name):
					names.push_back(name)
	return names


func can_remove_source_path(index: int) -> bool:
	var base := source_path_at(index)
	if base.is_empty():
		return true
	var label: String = base["name"].to_lower()
	var spawn := RegEx.new()
	spawn.compile("^(player|enemy)_[0-9]+$")
	if label == "edge_path" or spawn.search(label) != null:
		return fail("The mission may require the path named %s." % base["name"])
	if path_pointer_counts().get(base["id"], 0) != 1:
		return fail("The BZN may reference the native ID of %s." % base["name"])
	if package.path_codec.has_name_reference(path_source_bytes(), label):
		return fail("The BZN may refer to the name %s." % base["name"])
	for member: String in _reference_companion_names():
		var content := _member_reference_text(member)
		if content.to_lower().contains(label):
			return fail("%s may refer to %s." % [member, base["name"]])
	return true


func valid_path_fields(label: Variant, points: PackedVector2Array, kind: int, base: Dictionary) -> bool:
	var base_kind: int = base.get("type", -1)
	if not label is String or points.is_empty() or points.size() > PathCodec.MAX_POINTS or (kind != base_kind and kind not in [0, 1, 2]):
		return fail("Choose a valid path type and provide at least one point, or three for a loop.")
	if kind == 2 and points.size() < 3 and (base_kind != 2 or points.size() != base["points"].size()):
		return fail("A loop needs at least three points.")
	if label != base.get("name", "") or base.is_empty():
		var permitted := RegEx.new()
		permitted.compile("^[A-Za-z0-9_][A-Za-z0-9_. -]{0,63}$")
		if permitted.search(label) == null or label != label.strip_edges():
			return fail("Choose a path name using 1–64 ASCII letters, digits, spaces, underscores, dots or hyphens.")
	for point in points:
		if not point.is_finite():
			return fail("All path coordinates must be finite.")
	return true


func unique_path_name(index: int, label: String) -> bool:
	for other in path_indices():
		if other != index and label.nocasecmp_to(path_at(other)["name"]) == 0:
			if label != source_path_at(index).get("name") or path_at(other)["name"] != source_path_at(other).get("name"):
				return fail("Choose a unique path name.")
	return true


func set_path_edit_silent(index: int, data: Dictionary) -> void:
	if same_path_fields(source_path_at(index), data):
		path_edits.erase(index)
	else:
		path_edits[index] = data


func set_path_edit(index: int, data: Dictionary) -> void:
	set_path_edit_silent(index, data)
	paths_changed.emit()


func allocate_path_id() -> int:
	var ids := path_pointer_counts().duplicate()
	var id := 1
	for record in package.paths:
		id = maxi(id, int(record["id"]) + 1)
	if id > 4294967295:
		id = 1
	for slot in path_indices():
		ids[path_at(slot)["id"]] = true
	while ids.has(id):
		id = 1 if id == 4294967295 else id + 1
	return id


func create_paths_batch(specs: Array[Dictionary]) -> Array[int]:
	var created: Array[int] = []
	if not _admit_document_mutation("creating paths"):
		return created
	if not package.path_codec.can_resize or path_indices().size() + specs.size() > PathCodec.MAX_PATHS:
		fail("This native path table cannot accept that many paths.")
		return created
	var batch: Array[Dictionary] = []
	var next_index := package.paths.size()
	var taken_names := {}
	for slot in path_indices():
		taken_names[String(path_at(slot)["name"]).to_lower()] = true
	var used_ids := path_pointer_counts().duplicate()
	for slot in path_indices():
		used_ids[path_at(slot)["id"]] = true
	var next_id := allocate_path_id()
	for spec: Dictionary in specs:
		var label := String(spec.get("name", ""))
		var points: PackedVector2Array = spec.get("points", PackedVector2Array())
		var kind := int(spec.get("type", 0))
		if not valid_path_fields(label, points, kind, {}):
			return []
		if taken_names.has(label.to_lower()):
			fail("Choose a unique path name (duplicate: %s)." % label)
			return []
		taken_names[label.to_lower()] = true
		while path_edits.has(next_index):
			next_index += 1
		while used_ids.has(next_id):
			next_id = 1 if next_id == 4294967295 else next_id + 1
		used_ids[next_id] = true
		var data := {"id": next_id, "name": label, "points": points.duplicate(), "type": kind}
		batch.append({"index": next_index, "before": {}, "after": data})
		created.append(next_index)
		next_index += 1
	if batch.is_empty():
		return created
	push_history({"path_batch": batch})
	for item: Dictionary in batch:
		set_path_edit_silent(int(item["index"]), item["after"])
	paths_changed.emit()
	return created


func path_is_mission_referenced(index: int) -> bool:
	var base := source_path_at(index)
	if base.is_empty():
		return false
	var label: String = String(base["name"]).to_lower()
	var spawn := RegEx.new()
	spawn.compile("^(player|enemy)_[0-9]+$")
	if label == "edge_path" or spawn.search(label) != null:
		return true
	if package.path_codec.has_name_reference(path_source_bytes(), label):
		return true
	for member: String in _reference_companion_names():
		var content := _member_reference_text(member)
		if content.to_lower().contains(label):
			return true
	return false


func edit_paths_batch(changes: Array[Dictionary]) -> bool:
	if not _admit_document_mutation("editing paths"):
		return false
	if changes.is_empty():
		return true
	var active_indices := path_indices()
	if active_indices.size() > PathCodec.MAX_PATHS:
		return fail("The path table exceeds the maximum supported path count.")
	var staged := {}
	for slot: int in active_indices:
		var current := path_at(slot)
		staged[slot] = {
			"id": int(current["id"]),
			"name": String(current["name"]),
			"points": (current["points"] as PackedVector2Array).duplicate(),
			"type": int(current["type"]),
		}
	var seen_indices := {}
	var renamed_sources: Array[int] = []
	var candidate_batch: Array[Dictionary] = []
	for item: Dictionary in changes:
		if not item.has("index") or not item.has("name") or not item.has("points") or not item.has("type"):
			return fail("Invalid path batch item.")
		if not (item["index"] is int) or not (item["points"] is PackedVector2Array):
			return fail("Invalid path batch item fields.")
		var index := int(item["index"])
		if seen_indices.has(index):
			return fail("Batch contains duplicate path index %d." % index)
		seen_indices[index] = true
		if not staged.has(index):
			return fail("Select a supported native path.")
		var before: Dictionary = staged[index]
		var label := String(item["name"])
		var points: PackedVector2Array = item["points"]
		var kind := int(item["type"])
		var base := source_path_at(index)
		if not valid_path_fields(label, points, kind, base):
			return false
		for pt in points:
			if absf(pt.x) > MAX_EDITOR_ABS_HEIGHT or absf(pt.y) > MAX_EDITOR_ABS_HEIGHT:
				return fail("Path coordinates exceed supported map bounds.")
		var native_id := int(before["id"])
		if native_id <= 0 or native_id > 4294967295:
			return fail("Invalid native path ID.")
		var after := {"id": native_id, "name": label, "points": points.duplicate(), "type": kind}
		if label.nocasecmp_to(String(before["name"])) != 0 and not base.is_empty():
			renamed_sources.append(index)
		staged[index] = after
		if not same_path_fields(after, before):
			candidate_batch.append({"index": index, "before": before, "after": after})
	# Validate global invariants on the full proposed path table before mutating anything.
	var lower_names := {}
	var used_ids := {}
	for slot: int in staged:
		var entry: Dictionary = staged[slot]
		var lower := String(entry["name"]).to_lower()
		if lower_names.has(lower):
			var other: int = int(lower_names[lower])
			var both_untouched: bool = (String(entry["name"]) == String(source_path_at(slot).get("name", ""))
				and String(staged[other]["name"]) == String(source_path_at(other).get("name", ""))
				and not seen_indices.has(slot) and not seen_indices.has(other))
			if not both_untouched:
				return fail("Choose a unique path name (batch collision: %s)." % entry["name"])
		else:
			lower_names[lower] = slot
		var pid := int(entry["id"])
		if used_ids.has(pid):
			return fail("Duplicate native path ID %d in batch." % pid)
		used_ids[pid] = slot
	for index in renamed_sources:
		var orig_name := String(source_path_at(index).get("name", "")).to_lower()
		if not lower_names.has(orig_name) and path_is_mission_referenced(index):
			return fail("Cannot drop mission-referenced path name %s in batch." % source_path_at(index)["name"])
	if candidate_batch.is_empty():
		return true
	push_history({"path_batch": candidate_batch})
	for item: Dictionary in candidate_batch:
		set_path_edit_silent(int(item["index"]), item["after"])
	paths_changed.emit()
	return true


func clone_path(index: int, offset := Vector2(32.0, 32.0)) -> int:
	var source := path_at(index)
	if source.is_empty():
		fail("Select a path to clone.")
		return -1
	var base_name := String(source["name"])
	var candidate := ""
	for suffix in range(2, 999):
		var try_name := "%s_%d" % [base_name, suffix]
		if try_name.length() > 64:
			try_name = base_name.substr(0, maxi(1, 64 - str(suffix).length() - 1)) + "_" + str(suffix)
		var taken := false
		for other in path_indices():
			if try_name.nocasecmp_to(String(path_at(other)["name"])) == 0:
				taken = true
				break
		if not taken:
			candidate = try_name
			break
	if candidate.is_empty():
		fail("No unique clone path name available.")
		return -1
	var terrain := package.terrain
	var rect := Rect2(Vector2(terrain.origin) * Terrain.SPACING, Vector2((terrain.dimensions - Vector2i.ONE).maxi(1)) * Terrain.SPACING)
	var pts := PackedVector2Array()
	for pt: Vector2 in source["points"]:
		var shifted := pt + offset
		pts.append(Vector2(clampf(shifted.x, rect.position.x, rect.end.x), clampf(shifted.y, rect.position.y, rect.end.y)))
	return create_path(candidate, pts, int(source["type"]))


static func same_path_fields(left: Dictionary, right: Dictionary) -> bool:
	if left.is_empty() or right.is_empty():
		return left.is_empty() and right.is_empty()
	return left["id"] == right["id"] and left["name"] == right["name"] and left["points"] == right["points"] and left["type"] == right["type"]


func read_path_edits(saved: Variant) -> bool:
	if not saved is Dictionary or saved.size() > 2 * PathCodec.MAX_PATHS:
		return fail("Invalid project path edits.")
	var added_ids := {}
	for key: String in saved:
		var index := key.to_int()
		if str(index) != key or index < 0 or index >= package.paths.size() + PathCodec.MAX_PATHS:
			return fail("Invalid project path reference.")
		var entry: Variant = saved[key]
		var base := source_path_at(index)
		if entry == null:
			if base.is_empty() or not package.path_codec.can_resize:
				return fail("Invalid saved path removal.")
			if not can_remove_source_path(index):
				return false
			path_edits[index] = {}
			continue
		if not entry is Dictionary:
			return fail("Invalid project path record.")
		var id: int = base.get("id", 0)
		if base.is_empty():
			var new_id: Variant = entry.get("id")
			if not package.path_codec.can_resize or not valid_native_integer(new_id) or new_id == 0:
				return fail("Invalid saved native path ID.")
			id = int(new_id)
			if added_ids.has(id) or path_pointer_counts().has(id):
				return fail("Saved path IDs conflict with another native record.")
			added_ids[id] = true
		var position_list: Variant = entry.get("points")
		var kind: Variant = entry.get("type")
		if not position_list is Array or position_list.size() > PathCodec.MAX_POINTS or not valid_native_integer(kind):
			return fail("Invalid saved path geometry or type.")
		var points := PackedVector2Array()
		for pair: Variant in position_list:
			if not pair is Array or pair.size() != 2 or not (pair[0] is int or pair[0] is float) or not (pair[1] is int or pair[1] is float):
				return fail("Invalid saved path coordinate.")
			points.append(Vector2(pair[0], pair[1]))
		if not valid_path_fields(entry.get("name"), points, int(kind), base):
			return false
		path_edits[index] = {"id": id, "name": entry["name"], "points": points, "type": int(kind)}
	if path_indices().size() > PathCodec.MAX_PATHS:
		return fail("The project has too many paths.")
	for index: int in path_edits:
		var entry := path_at(index)
		if not entry.is_empty() and not unique_path_name(index, entry["name"]):
			return false
	return true


func valid_native_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value <= 4294967295 and value == floorf(value)


func read_object_edits(saved: Variant) -> bool:
	if not saved is Dictionary or saved.size() > package.objects.size():
		return fail("Invalid project object edits.")
	for key: String in saved:
		var index := key.to_int()
		var fields: Variant = saved[key]
		if str(index) != key or index < 0 or index >= package.objects.size():
			return fail("Invalid project object reference.")
		if fields is Array and fields.size() == 3:
			for value in fields:
				if not (value is float or value is int) or not is_finite(value):
					return fail("Invalid saved object coordinate.")
			var legacy := Vector3(fields[0], fields[1], fields[2])
			if not valid_object_position(legacy):
				return fail("Saved object position is outside the supported map.")
			set_object_edit(index, Transform3D(package.objects[index]["transform"].basis, legacy))
			continue
		if not fields is Dictionary or not valid_object_edit(index, fields):
			return fail("Invalid saved object edit.")
		set_object_edit(index, Transform3D(read_saved_basis(fields["basis"]), Vector3(fields["position"][0], fields["position"][1], fields["position"][2])))
	return true


func read_object_label_edits(saved: Variant) -> bool:
	if saved == null:
		return true
	if not saved is Dictionary or saved.size() > package.objects.size():
		return fail("Invalid project object label edits.")
	for key: String in saved:
		var index := key.to_int()
		var value: Variant = saved[key]
		if str(index) != key or index < 0 or index >= package.objects.size() or not (value is String) \
				or not valid_object_label(String(value)):
			return fail("Invalid saved object label edit.")
		set_base_object_label(index, String(value))
	return true


func read_object_odf_edits(saved: Variant) -> bool:
	if saved == null:
		return true
	if not saved is Dictionary or saved.size() > package.objects.size():
		return fail("Invalid project object ODF edits.")
	for key: String in saved:
		var index := key.to_int()
		var value: Variant = saved[key]
		if str(index) != key or index < 0 or index >= package.objects.size() or not (value is String):
			return fail("Invalid saved object ODF edit.")
		var clean := String(value).strip_edges()
		if clean.is_empty() or clean.length() > 127 or clean.get_file() != clean or ":" in clean:
			return fail("Invalid saved object ODF identifier.")
		set_base_object_odf(index, clean)
	return true


func read_water_edits(saved: Variant) -> bool:
	if package.water == null:
		return true if saved == null or (saved is Dictionary and saved.is_empty()) else fail("This map has no native water.")
	if not saved is Dictionary or saved.size() > WATER_LAYERS:
		return fail("Invalid project water edits.")
	for key: String in saved:
		var layer := key.to_int()
		if str(layer) != key or not valid_water_layer(layer):
			return fail("Invalid project water layer.")
		var entry: Variant = saved[key]
		if not entry is Dictionary:
			return fail("Invalid project water record.")
		var height: Variant = entry.get("height", null)
		if height != null:
			if not (height is float or height is int) or not is_finite(float(height)) or absf(float(height)) > Water.MAX_HEIGHT:
				return fail("Invalid saved water elevation.")
			set_water_height(layer, float(height), false)
		var cover: Variant = entry.get("cover", null)
		if cover != null:
			if not cover is Dictionary or cover.size() > package.water.width * package.water.depth:
				return fail("Invalid saved water coverage.")
			for block_key: String in cover:
				var block := block_key.to_int()
				if str(block) != block_key or block < 0 or block >= package.water.width * package.water.depth:
					return fail("Invalid saved water coverage reference.")
				var value: Variant = cover[block_key]
				if not (value is bool):
					return fail("Invalid saved water coverage value.")
				set_water_cover(layer, block, value)
	return true


func valid_water_layer(layer: int) -> bool:
	return package.water != null and layer >= 0 and layer < WATER_LAYERS


func water_block_count() -> int:
	var water := package.water
	return water.width * water.depth if water != null else 0


func water_base_cover(layer: int) -> Dictionary:
	if not water_base.has(layer):
		var result := {}
		for record: Dictionary in package.water.layers:
			if int(record["index"]) == layer:
				for tile: Vector2 in record["tiles"]:
					result[int(tile.y) * package.water.width + int(tile.x)] = true
				break
		water_base[layer] = result
	return water_base[layer]


func water_effective_cover(layer: int) -> Dictionary:
	var result := water_base_cover(layer).duplicate()
	if water_edits.has(layer):
		for block: int in water_edits[layer]:
			if water_edits[layer][block]:
				result[block] = true
			else:
				result.erase(block)
	return result


func water_cover_count(layer: int) -> int:
	return water_effective_cover(layer).size()


func water_layer_height(layer: int) -> float:
	if water_heights.has(layer):
		return float(water_heights[layer])
	return Water.layer_height(package.water_bytes, layer)


func water_layers_effective() -> Array:
	var result: Array = []
	if package.water == null:
		return result
	for layer in WATER_LAYERS:
		var cover := water_effective_cover(layer)
		if cover.is_empty():
			continue
		var blocks := cover.keys()
		blocks.sort()
		var tiles := PackedVector2Array()
		for block: int in blocks:
			tiles.append(Vector2(block % package.water.width, block / package.water.width))
		result.append({"index": layer, "height": water_layer_height(layer), "tiles": tiles})
	return result


func set_water_height(layer: int, height: float, announce := true) -> bool:
	if not valid_water_layer(layer) or not is_finite(height) or absf(height) > Water.MAX_HEIGHT:
		return fail("Choose a water layer and a finite elevation within ±100000 m.")
	var before := water_layer_height(layer)
	if before == height:
		return true
	if not _admit_document_mutation("changing water height"):
		return false
	set_water_height_internal(layer, height)
	if announce:
		push_history({"water_height": layer, "before": before, "after": height})
	water_changed.emit()
	return true


func set_water_height_internal(layer: int, height: float) -> void:
	if height == Water.layer_height(package.water_bytes, layer):
		water_heights.erase(layer)
	else:
		water_heights[layer] = height


func set_water_cover(layer: int, block: int, value: bool) -> void:
	if water_base_cover(layer).get(block, false) == value:
		var record: Dictionary = water_edits.get(layer, {})
		record.erase(block)
		if record.is_empty():
			water_edits.erase(layer)
		else:
			water_edits[layer] = record
		return
	if not water_edits.has(layer):
		water_edits[layer] = {}
	water_edits[layer][block] = value


func begin_water_stroke() -> bool:
	if has_active_edit_gesture():
		return fail("Finish the current edit before painting water.")
	if has_active_preview_context():
		return fail("Clear the terrain preview before painting water.")
	water_stroke = {}
	water_stroke_active = true
	return true


func water_dab(point: Vector2, radius_m: float, layer: int, add: bool) -> void:
	if not water_stroke_active or not valid_water_layer(layer) or not is_finite(radius_m) or radius_m <= 0.0 or radius_m > 1024.0:
		return
	if water_stroke_layer < 0:
		water_stroke_layer = layer
	elif water_stroke_layer != layer:
		return
	var water := package.water
	var block_m := Terrain.SPACING * Terrain.BLOCK
	var radius := radius_m / block_m
	var center := Vector2(point.x, point.y) / WATER_BLOCK
	var cover := water_effective_cover(layer)
	for block in water_block_count():
		var column := block % water.width
		var row := block / water.width
		var nearest := center.clamp(Vector2(column, row), Vector2(column + 1.0, row + 1.0))
		if center.distance_to(nearest) > radius:
			continue
		if not water_stroke.has(block):
			water_stroke[block] = cover.get(block, false)
		set_water_cover(layer, block, add)
	water_changed.emit()


func end_water_stroke(_layer: int = -1) -> void:
	if not water_stroke_active:
		return
	var layer := water_stroke_layer if water_stroke_layer >= 0 else _layer
	water_stroke_active = false
	water_stroke_layer = -1
	if water_stroke.is_empty() or not valid_water_layer(layer):
		water_stroke = {}
		return
	var after := {}
	for block: int in water_stroke:
		after[block] = water_effective_cover(layer).get(block, false)
	push_history({"water": layer, "before": water_stroke.duplicate(), "after": after})
	water_stroke = {}


## Abort an in-flight water stroke and restore the cover values captured at the
## first dab. A cancelled gesture must never create history.
func cancel_water_stroke(_layer: int = -1) -> void:
	if not water_stroke_active:
		return
	var layer := water_stroke_layer if water_stroke_layer >= 0 else _layer
	var restore: Dictionary = water_stroke.duplicate()
	water_stroke_active = false
	water_stroke_layer = -1
	water_stroke = {}
	if restore.is_empty() or not valid_water_layer(layer):
		return
	for block: int in restore:
		set_water_cover(layer, block, bool(restore[block]))
	water_changed.emit()


func has_water_file_edits() -> bool:
	return not water_edits.is_empty() or not water_heights.is_empty()


func read_object_removals(saved: Variant) -> bool:
	if saved == null:
		saved = []
	if not saved is Array or saved.size() > package.objects.size() or object_removals.size() + saved.size() > package.objects.size():
		return fail("Invalid project object removals.")
	for value: Variant in saved:
		if not valid_native_integer(value):
			return fail("Invalid project object removal reference.")
		var index := int(value)
		if index < 0 or index >= package.objects.size() or object_removals.has(index):
			return fail("Invalid project object removal reference.")
		remove_base_object(index, false)
	return true


func read_object_additions(saved: Variant) -> bool:
	if not saved is Array or saved.size() > 8192 - package.objects.size():
		return fail("Invalid project object insertions.")
	for item: Variant in saved:
		if not item is Dictionary or not valid_object_insertion(item):
			return fail("Invalid project object insertion.")
		var addition: Dictionary = item.duplicate()
		addition["transform"] = Transform3D(read_saved_basis(item["basis"]), Vector3(item["position"][0], item["position"][1], item["position"][2]))
		next_object_id = maxi(next_object_id, int(item["id"]) + 1)
		object_additions.append(addition)
	return true


func valid_object_edit(index: int, fields: Dictionary) -> bool:
	var position: Variant = fields.get("position")
	if not position is Array or position.size() != 3:
		return false
	for value in position:
		if not (value is float or value is int) or not is_finite(value):
			return false
	if not valid_object_position(Vector3(position[0], position[1], position[2])):
		return false
	return valid_basis_array(fields.get("basis", []))


func valid_object_insertion(item: Dictionary) -> bool:
	var template: Variant = item.get("template")
	var is_native_class := bool(item.get("native_class", false))
	var index := -1
	if is_native_class:
		if not ((template is int or template is float) and is_finite(template) and int(template) == -1):
			return false
		var odf_v: Variant = item.get("odf", "")
		if not (odf_v is String) or not BznObjects.supports_native_new_class(String(odf_v), package.bzn_version):
			return false
		var team_v: Variant = item.get("team", 0)
		if not valid_native_integer(team_v) or int(team_v) < 0 or int(team_v) > 15:
			return false
	else:
		if not valid_native_integer(template):
			return false
		index = int(template)
		if index < 0 or index >= package.objects.size():
			return false
	if not valid_native_integer(item.get("sequence")) or not valid_native_integer(item.get("id")):
		return false
	if sequence_taken(int(item["sequence"])):
		return false
	var label: Variant = item.get("label", "")
	if not label is String or not valid_object_label(String(label)):
		return false
	return valid_object_edit(index, item)


func valid_basis_array(values: Variant) -> bool:
	if not values is Array or values.size() not in [0, 9]:
		return false
	for value in values:
		if not (value is float or value is int) or not is_finite(value):
			return false
	return true


func read_saved_basis(values: Variant) -> Basis:
	if values is Array and values.size() == 9:
		return Basis(Vector3(values[0], values[1], values[2]), Vector3(values[3], values[4], values[5]), Vector3(values[6], values[7], values[8]))
	return Basis()


func object_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for base in _surviving_object_bases():
		result.append({"base": base})
	for slot in object_additions.size():
		result.append({"added": slot})
	return result


func object_stable_key_for_entry(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	if entry.has("added"):
		var slot := int(entry["added"])
		if slot >= 0 and slot < object_additions.size():
			return "obj:add:%d" % int(object_additions[slot].get("id", slot))
		return ""
	var base := int(entry.get("base", -1))
	return "obj:base:%d" % base if base >= 0 else ""


func object_stable_key(view: int) -> String:
	return object_stable_key_for_entry(object_entry(view))


func view_for_object_stable_key(key: String) -> int:
	if key.is_empty():
		return -1
	var entries := object_entries()
	for view in entries.size():
		if object_stable_key_for_entry(entries[view]) == key:
			return view
	return -1


func object_odf_for_entry(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	if entry.has("added"):
		var slot := int(entry["added"])
		if slot < 0 or slot >= object_additions.size():
			return ""
		var add: Dictionary = object_additions[slot]
		if add.has("odf") and not String(add["odf"]).is_empty():
			return String(add["odf"])
		var tpl_idx := int(add.get("template", -1))
		if object_odf_edits.has(tpl_idx):
			return String(object_odf_edits[tpl_idx])
		return String(package.objects[tpl_idx].get("odf", "")) if tpl_idx >= 0 and tpl_idx < package.objects.size() else ""
	var base := int(entry.get("base", -1))
	if base < 0 or base >= package.objects.size():
		return ""
	if object_odf_edits.has(base):
		return String(object_odf_edits[base])
	return String(package.objects[base].get("odf", ""))


func object_team_for_entry(entry: Dictionary) -> int:
	if entry.is_empty():
		return 0
	if entry.has("added"):
		var slot := int(entry["added"])
		if slot < 0 or slot >= object_additions.size():
			return 0
		var add: Dictionary = object_additions[slot]
		if add.has("team"):
			return int(add["team"])
		var tpl_idx := int(add.get("template", -1))
		return int(package.objects[tpl_idx].get("team", 0)) if tpl_idx >= 0 and tpl_idx < package.objects.size() else 0
	var base := int(entry.get("base", -1))
	return int(package.objects[base].get("team", 0)) if base >= 0 and base < package.objects.size() else 0


func object_label_for_entry(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	if entry.has("added"):
		var slot := int(entry["added"])
		if slot < 0 or slot >= object_additions.size():
			return ""
		return String(object_additions[slot].get("label", ""))
	var base := int(entry.get("base", -1))
	if base < 0 or base >= package.objects.size():
		return ""
	if object_label_edits.has(base):
		return String(object_label_edits[base])
	return String(package.objects[base].get("label", ""))


func object_count() -> int:
	return package.objects.size() - object_removals.size() + object_additions.size()


func _surviving_object_bases() -> PackedInt32Array:
	if _object_view_bases_valid and _object_view_bases_count == package.objects.size():
		return _object_view_bases
	_object_view_bases.clear()
	for index in package.objects.size():
		if not object_removals.has(index):
			_object_view_bases.append(index)
	_object_view_bases_count = package.objects.size()
	_object_view_bases_valid = true
	return _object_view_bases


func _invalidate_object_views() -> void:
	_object_view_bases_valid = false


func object_entry(view: int) -> Dictionary:
	if view < 0:
		return {}
	var bases := _surviving_object_bases()
	if view < bases.size():
		return {"base": bases[view]}
	var slot := view - bases.size()
	if slot >= 0 and slot < object_additions.size():
		return {"added": slot}
	return {}


func object_is_added(view: int) -> bool:
	return view >= 0 and object_entry(view).has("added")


func object_addition(view: int) -> Dictionary:
	var entry := object_entry(view)
	var slot: int = entry.get("added", -1)
	return object_additions[slot] if slot >= 0 and slot < object_additions.size() else {}


func object_template(view: int) -> Dictionary:
	var entry := object_entry(view)
	if entry.has("added"):
		var template: int = int(object_addition(view)["template"])
		return package.objects[template] if template >= 0 and template < package.objects.size() else {}
	if entry.is_empty():
		return {}
	return package.objects[int(entry["base"])]


func object_actual_index(view: int) -> int:
	var entry := object_entry(view)
	return int(entry["base"]) if not entry.is_empty() else -1


func object_position(view: int) -> Vector3:
	if object_is_added(view):
		return object_addition(view)["transform"].origin
	var base := object_actual_index(view)
	if base < 0:
		return Vector3.INF
	var edit: Dictionary = object_edits.get(base, {})
	if edit.is_empty():
		return package.objects[base]["transform"].origin
	return Transform3D(edit["basis"], edit["position"]).origin


func object_transform(view: int) -> Transform3D:
	if object_is_added(view):
		return object_addition(view)["transform"]
	var base := object_actual_index(view)
	if base < 0:
		return Transform3D()
	var edit: Dictionary = object_edits.get(base, {})
	if edit.is_empty():
		return package.objects[base]["transform"]
	return Transform3D(edit["basis"], edit["position"])


func object_odf(view: int) -> String:
	if object_is_added(view):
		var add := object_addition(view)
		if add.has("odf") and not String(add["odf"]).is_empty():
			return String(add["odf"])
		var tpl_idx := int(add.get("template", -1))
		if object_odf_edits.has(tpl_idx):
			return String(object_odf_edits[tpl_idx])
	else:
		var base := object_actual_index(view)
		if object_odf_edits.has(base):
			return String(object_odf_edits[base])
	return String(object_template(view).get("odf", ""))


func set_base_object_odf(base: int, new_odf: String) -> void:
	if base < 0 or base >= package.objects.size():
		return
	var orig := String(package.objects[base].get("odf", ""))
	if orig == new_odf or new_odf.is_empty():
		object_odf_edits.erase(base)
	else:
		object_odf_edits[base] = new_odf


func convert_objects_to_profile(target_mod_id: String, target_mission_id: String = "", manual_map: Dictionary = {}, allow_drop_vrv: bool = false) -> Dictionary:
	if not _admit_document_mutation("converting objects"):
		return {"ok": false, "error": error}
	var tgt_mod := target_mod_id.strip_edges().to_lower()
	var tgt_mis := target_mission_id.strip_edges().to_lower() if not target_mission_id.strip_edges().is_empty() else mission_profile
	if not valid_mod_profile_id(tgt_mod) or not valid_mission_profile_id(tgt_mis):
		fail("Invalid target profile identifiers for conversion.")
		return {"ok": false, "error": error}
	var effective_entries: Array = []
	var base_for_slot: Array[int] = []
	for base in package.objects.size():
		if object_removals.has(base):
			continue
		var entry: Dictionary = package.objects[base].duplicate(true)
		if object_odf_edits.has(base):
			entry["odf"] = String(object_odf_edits[base])
		if object_label_edits.has(base):
			entry["label"] = String(object_label_edits[base])
		effective_entries.append(entry)
		base_for_slot.append(base)
	var ptr_counts := path_pointer_counts()
	var plan := ModRegistry.plan_bzn_odf_conversion(effective_entries, ptr_counts, tgt_mod, manual_map, allow_drop_vrv)
	if not bool(plan.get("ok", false)):
		var msg := "; ".join(plan.get("unsupported", ["Unsupported ODF conversion"]))
		fail(msg)
		return {"ok": false, "error": msg, "plan": plan}
	var before_state := {
		"engine": engine_profile,
		"mod": mod_profile,
		"mission": mission_profile,
		"explicit": profile_explicit,
		"odf_edits": object_odf_edits.duplicate(),
		"removals": object_removals.duplicate(),
		"has_dll": has_mission_dll_override,
		"dll": mission_dll_override,
	}
	var next_odf_edits := object_odf_edits.duplicate()
	var plan_edits: Dictionary = plan["odfEdits"]
	for slot_idx: int in plan_edits:
		var base_idx := base_for_slot[slot_idx]
		var next_odf := String(plan_edits[slot_idx])
		if String(package.objects[base_idx].get("odf", "")) == next_odf:
			next_odf_edits.erase(base_idx)
		else:
			next_odf_edits[base_idx] = next_odf
	var next_removals := object_removals.duplicate()
	for slot_idx: int in plan["removals"]:
		next_removals[base_for_slot[slot_idx]] = true
	var next_has_dll := has_mission_dll_override
	var next_dll := mission_dll_override
	if tgt_mis != "custom-dll":
		var expected_dll := String(MissionProfiles.expected_dll(tgt_mis, tgt_mod)).strip_edges()
		var base_dll := String(package.mission_dll) if package != null else ""
		next_has_dll = expected_dll != base_dll
		next_dll = expected_dll if next_has_dll else ""
	var after_state := {
		"engine": engine_profile,
		"mod": tgt_mod,
		"mission": tgt_mis,
		"explicit": true,
		"odf_edits": next_odf_edits,
		"removals": next_removals,
		"has_dll": next_has_dll,
		"dll": next_dll,
	}
	if before_state != after_state:
		push_history({"profile_conversion": true, "before": before_state, "after": after_state})
		_apply_profile_conversion(after_state)
	return {"ok": true, "error": "", "plan": plan, "replacedCount": plan_edits.size(), "removedCount": (plan["removals"] as Array).size()}


func _apply_profile_conversion(state: Dictionary) -> void:
	engine_profile = String(state["engine"])
	mod_profile = String(state["mod"])
	mission_profile = String(state["mission"])
	profile_explicit = bool(state["explicit"])
	object_odf_edits = (state["odf_edits"] as Dictionary).duplicate()
	object_removals = (state["removals"] as Dictionary).duplicate()
	_invalidate_object_views()
	has_mission_dll_override = bool(state.get("has_dll", false))
	mission_dll_override = String(state.get("dll", ""))
	objects_changed.emit()
	profile_changed.emit()


func object_label(view: int) -> String:
	if object_is_added(view):
		return String(object_addition(view).get("label", ""))
	var base := object_actual_index(view)
	if object_label_edits.has(base):
		return String(object_label_edits[base])
	return String(object_template(view).get("label", ""))


func object_team(view: int) -> int:
	if object_is_added(view):
		var add := object_addition(view)
		if add.has("team"):
			return int(add["team"])
	return int(object_template(view).get("team", 0))


func object_sequence(view: int) -> int:
	var seq := int(object_addition(view).get("sequence", 0)) if object_is_added(view) else int(object_template(view).get("sequence", 0))
	var lbl := object_label(view)
	if not lbl.is_empty():
		return seq & ~0x800000
	if object_is_added(view) or object_label_edits.has(object_actual_index(view)):
		return seq | 0x800000
	return seq


func object_pool_reference(view: int) -> int:
	# The base object that supplies the mesh, team and pool for this view.
	var entry := object_entry(view)
	if entry.is_empty():
		return -1
	if entry.has("added"):
		return int(object_addition(view).get("template", -1))
	return int(entry["base"])


func has_object_file_edits() -> bool:
	return not object_edits.is_empty() or not object_label_edits.is_empty() or not object_odf_edits.is_empty() or not object_removals.is_empty() or not object_additions.is_empty()


func move_object(view: int, position: Vector3) -> bool:
	if not _admit_document_mutation("moving objects"):
		return false
	if not valid_view_object(view) or not valid_object_position(position):
		return fail("Choose a finite object position on the terrain.")
	var before := object_transform(view)
	var after := Transform3D(before.basis, position)
	if before == after:
		return true
	push_history({"object": object_history_key(view), "before": before, "after": after})
	set_object_transform(view, after)
	return true


func move_objects_batch(views: Array[int], delta: Vector3) -> bool:
	if not _admit_document_mutation("moving objects"):
		return false
	if views.is_empty() or not delta.is_finite():
		return fail("Select one or more objects and a finite offset.")
	var unique_views: Array[int] = []
	var seen := {}
	for v in views:
		if seen.has(v):
			continue
		if not valid_view_object(v):
			return fail("Selection contains an invalid object index.")
		seen[v] = true
		unique_views.append(v)
	if unique_views.is_empty():
		return fail("Select one or more valid objects.")
	if delta.length_squared() <= 1e-10:
		return true
	var batch: Array[Dictionary] = []
	for v in unique_views:
		var before := object_transform(v)
		var next_pos := before.origin + delta
		if not valid_object_position(next_pos):
			return fail("Group move places object #%d outside the supported terrain bounds." % v)
		var after := Transform3D(before.basis, next_pos)
		if before != after:
			batch.append({"key": object_history_key(v), "before": before, "after": after})
	if batch.is_empty():
		return true
	push_history({"object_batch": batch})
	for item: Dictionary in batch:
		apply_object_transform(item["key"], item["after"])
	return true


## Applies one explicit transform per selected object as a single atomic history
## entry. Used by tools that need a per-object result (e.g. Place to Floor on a
## sloped terrain) but must still undo as one operation.
func set_object_transforms_batch(views: Array[int], transforms: Array[Transform3D]) -> bool:
	if not _admit_document_mutation("transforming objects"):
		return false
	if views.is_empty() or views.size() != transforms.size():
		return fail("Select one object per requested transform.")
	var batch: Array[Dictionary] = []
	for index in views.size():
		var v := views[index]
		var after: Transform3D = transforms[index]
		if not valid_view_object(v):
			return fail("Selection contains an invalid object index.")
		if not after.basis.is_finite() or not valid_object_position(after.origin):
			return fail("Object #%d would move outside the supported terrain bounds." % v)
		var before := object_transform(v)
		if before != after:
			batch.append({"key": object_history_key(v), "before": before, "after": after})
	if batch.is_empty():
		return true
	push_history({"object_batch": batch})
	for item: Dictionary in batch:
		apply_object_transform(item["key"], item["after"])
	return true


func rotate_object(view: int, radians: float) -> bool:
	if not _admit_document_mutation("rotating objects"):
		return false
	if not valid_view_object(view) or not is_finite(radians):
		return fail("Select an object and a finite rotation.")
	var before := object_transform(view)
	var problem := ObjectOrientation.orientation_problem(before.basis)
	if not problem.is_empty():
		return fail(problem)
	var rotated := before.basis.rotated(Vector3.UP, radians)
	var after := Transform3D(rotated, before.origin)
	if before == after:
		return true
	push_history({"object": object_history_key(view), "before": before, "after": after})
	set_object_transform(view, after)
	return true


## Rotates one object about a local axis: X = pitch, Y = yaw, Z = roll. The
## native BZN record stores the complete 3x3 basis, so pitch and roll travel the
## same verified writer path as yaw. The orientation rotation changes while the
## existing scale columns survive; an unsupported basis is refused untouched.
func rotate_object_local(view: int, axis: Vector3, radians: float) -> bool:
	if not _admit_document_mutation("rotating objects"):
		return false
	if not valid_view_object(view) or not axis.is_finite() or axis.length_squared() <= 1e-12 or not is_finite(radians):
		return fail("Select an object, a finite local axis and a finite rotation.")
	var before := object_transform(view)
	var composed := ObjectOrientation.compose_local(before.basis, axis, radians)
	if not bool(composed.get("ok", false)):
		return fail(String(composed.get("error", "The object basis cannot be reoriented safely.")))
	var after := Transform3D(composed["basis"], before.origin)
	if before == after:
		return true
	push_history({"object": object_history_key(view), "before": before, "after": after})
	set_object_transform(view, after)
	return true


## Sets one object's absolute orientation from pitch/yaw/roll degrees, keeping
## its origin and scale columns. Godot's default YXZ Euler order matches the
## existing Yaw control; the complete native basis is written so save/reopen and
## export reproduce the same orientation. A no-op when the requested basis
## already matches.
func set_object_rotation(view: int, pitch_deg: float, yaw_deg: float, roll_deg: float) -> bool:
	if not _admit_document_mutation("rotating objects"):
		return false
	if not valid_view_object(view) or not is_finite(pitch_deg) or not is_finite(yaw_deg) or not is_finite(roll_deg):
		return fail("Select an object and finite pitch, yaw and roll.")
	var before := object_transform(view)
	var composed := ObjectOrientation.compose_absolute(before.basis, pitch_deg, yaw_deg, roll_deg)
	if not bool(composed.get("ok", false)):
		return fail(String(composed.get("error", "The object basis cannot be reoriented safely.")))
	var after := Transform3D(composed["basis"], before.origin)
	if before.is_equal_approx(after):
		return true
	push_history({"object": object_history_key(view), "before": before, "after": after})
	set_object_transform(view, after)
	return true


## Empty when this object's native basis can safely accept orientation edits;
## otherwise the exact reason the UI shows and the writer refuses with.
func object_orientation_problem(view: int) -> String:
	if not valid_view_object(view):
		return "Select one valid object."
	return ObjectOrientation.orientation_problem(object_transform(view).basis)


## Group rotation around an explicit pivot: one atomic history entry, relative
## offsets preserved, every result position validated before any write.
func rotate_objects_batch(views: Array[int], pivot: Vector3, radians: float) -> bool:
	if not _admit_document_mutation("rotating objects"):
		return false
	if views.is_empty() or not pivot.is_finite() or not is_finite(radians):
		return fail("Select one or more objects, a finite pivot and a finite rotation.")
	var unique_views: Array[int] = []
	var seen := {}
	for v in views:
		if seen.has(v):
			continue
		if not valid_view_object(v):
			return fail("Selection contains an invalid object index.")
		seen[v] = true
		unique_views.append(v)
	if unique_views.is_empty():
		return fail("Select one or more valid objects.")
	var batch: Array[Dictionary] = []
	for v in unique_views:
		var before := object_transform(v)
		var problem := ObjectOrientation.orientation_problem(before.basis)
		if not problem.is_empty():
			return fail("Object #%d: %s" % [v, problem])
		var offset := before.origin - pivot
		var after := Transform3D(before.basis.rotated(Vector3.UP, radians), pivot + offset.rotated(Vector3.UP, radians))
		if not valid_object_position(after.origin):
			return fail("Group rotation places object #%d outside the supported terrain bounds." % v)
		if before != after:
			batch.append({"key": object_history_key(v), "before": before, "after": after})
	if batch.is_empty():
		return true
	push_history({"object_batch": batch})
	for item: Dictionary in batch:
		apply_object_transform(item["key"], item["after"])
	return true


func sequence_taken(sequence: int) -> bool:
	for entry in package.objects:
		if int(entry["sequence"]) == sequence:
			return true
	for addition in object_additions:
		if int(addition["sequence"]) == sequence:
			return true
	return false


func fresh_sequence(template: Dictionary) -> int:
	var mask := int(template["sequence"]) & 0x800000
	var low := int(template["sequence"]) & 0x7fffff
	for entry in package.objects:
		low = maxi(low, int(entry["sequence"]) & 0x7fffff)
	for addition in object_additions:
		low = maxi(low, int(addition["sequence"]) & 0x7fffff)
	for attempt in 65535:
		var candidate := (low + 1 + attempt) & 0x7fffff
		if not sequence_taken(candidate | mask):
			return candidate | mask
	return -1


func copy_label(template: Dictionary) -> String:
	var label: String = template.get("label", "")
	if label == "":
		return ""
	for suffix in range(2, 999):
		var candidate := label + "_" + str(suffix)
		if candidate.length() > 128:
			candidate = label.substr(0, maxf(1, 128 - str(suffix).length() - 1)) + "_" + str(suffix)
		if not label_taken(candidate):
			return candidate
	return label


func label_taken(label: String) -> bool:
	for entry in package.objects:
		if String(entry["label"]) == label:
			return true
	for addition in object_additions:
		if String(addition["label"]) == label:
			return true
	return false


func fresh_sequence_for_new(auto_label: bool = true) -> int:
	var mask := 0x800000 if auto_label else 0
	var low := 1
	for entry in package.objects:
		low = maxi(low, int(entry["sequence"]) & 0x7fffff)
	for addition in object_additions:
		low = maxi(low, int(addition["sequence"]) & 0x7fffff)
	for attempt in 65535:
		var candidate := (low + 1 + attempt) & 0x7fffff
		if candidate > 0 and not sequence_taken(candidate | mask) and not sequence_taken(candidate | (0 if auto_label else 0x800000)):
			return candidate | mask
	return -1


func place_native_object(odf: String, position: Vector3, team: int = -1, label: String = "") -> int:
	if not _admit_document_mutation("placing objects"):
		return -1
	if not valid_object_position(position):
		fail("Choose a finite object position on the terrain.")
		return -1
	if object_count() >= 8192:
		fail("Object count has reached the native BZN limit (8192).")
		return -1
	var count_cap := Layouts.capability_status(package.layout_id, Layouts.EDIT_OBJECT_COUNT)
	if not (count_cap in ["NATIVE", "BAKED"]):
		fail("Native object insertion is not supported on BZN layout %s (%s)." % [package.layout_id, count_cap])
		return -1
	if not BznObjects.supports_native_new_class(odf, package.bzn_version):
		fail("No verified class-specific native BZN builder exists for '%s' on BZN %d." % [odf, package.bzn_version])
		return -1
	var clean_label := label.strip_edges()
	if not valid_object_label(clean_label):
		fail("Choose a valid ASCII label of at most 128 characters.")
		return -1
	var spec := BznObjects.native_class_spec(odf)
	var canonical_odf := String(spec["odf"])
	var chosen_team := clampi(team if team >= 0 else int(spec.get("defaultTeam", 0)), 0, 15)
	var sequence := fresh_sequence_for_new(clean_label.is_empty())
	if sequence < 0:
		fail("No unused native object sequence is available.")
		return -1
	var addition := {
		"id": next_object_id,
		"template": -1,
		"native_class": true,
		"builder": String(spec["builder"]),
		"odf": canonical_odf,
		"team": chosen_team,
		"label": clean_label,
		"sequence": sequence,
		"position": [position.x, position.y, position.z],
		"basis": [],
		"transform": Transform3D(Basis.IDENTITY, position),
	}
	push_history({"object_add": addition, "slot": object_additions.size()})
	object_additions.append(addition)
	next_object_id += 1
	objects_changed.emit()
	return object_count() - 1


func duplicate_object(view: int, position: Vector3, label_override: Variant = null) -> int:
	if not _admit_document_mutation("duplicating objects"):
		return -1
	if not valid_view_object(view) or not valid_object_position(position):
		fail("Choose a finite object position on the terrain.")
		return -1
	if object_count() >= 8192:
		fail("Object count has reached the native BZN limit (8192).")
		return -1
	if label_override != null and (not (label_override is String) or not valid_object_label(String(label_override))):
		fail("Choose a valid ASCII label of at most 128 characters.")
		return -1
	if object_is_added(view) and bool(object_addition(view).get("native_class", false)):
		var src_add := object_addition(view)
		var next_lbl := String(label_override) if label_override != null else copy_label({"label": String(src_add.get("label", ""))})
		var placed := place_native_object(String(src_add["odf"]), position, int(src_add.get("team", 0)), next_lbl)
		if placed >= 0:
			var src_xf := object_transform(view)
			object_addition(placed)["transform"] = Transform3D(src_xf.basis, position)
		return placed
	var template := object_template(view)
	if template.is_empty():
		fail("Missing native object template.")
		return -1
	var sequence := fresh_sequence(template)
	if sequence < 0:
		fail("No unused native object sequence is available.")
		return -1
	var entry := object_entry(view)
	var template_base := int(object_addition(view)["template"]) if entry.has("added") else int(entry["base"])
	if template_base < 0 or template_base >= package.objects.size():
		fail("Missing native object template.")
		return -1
	var chosen_label := String(label_override) if label_override != null else copy_label(template)
	var addition := {"id": next_object_id, "template": template_base,
		"label": chosen_label, "sequence": sequence, "position": [0.0, 0.0, 0.0], "basis": []}
	var transform := object_transform(view)
	addition["transform"] = Transform3D(transform.basis, position)
	push_history({"object_add": addition, "slot": object_additions.size()})
	object_additions.append(addition)
	next_object_id += 1
	objects_changed.emit()
	return object_count() - 1


func duplicate_sound_point(view: int, position: Vector3, sound_label: String) -> int:
	if not _admit_document_mutation("duplicating sound points"):
		return -1
	if not valid_view_object(view):
		fail("Select an existing %s sound point first." % SOUND_POINT_ODF)
		return -1
	if not object_is_sound_point(view):
		fail("Object #%d (%s) is not a %s sound point. Only %s objects can be duplicated as sound points." % [
			view, object_odf(view), SOUND_POINT_ODF, SOUND_POINT_ODF])
		return -1
	if sound_point(sound_label).is_empty():
		fail("Invalid VRV sound point label syntax.")
		return -1
	return duplicate_object(view, position, sound_label)


func remove_object(view: int) -> bool:
	if not _admit_document_mutation("removing objects"):
		return false
	if not valid_view_object(view):
		return fail("Select an object to remove.")
	var entry := object_entry(view)
	if entry.has("added"):
		var slot: int = int(entry["added"])
		var addition: Dictionary = object_additions[slot]
		push_history({"object_add_removed": addition, "slot": slot})
		object_additions.remove_at(slot)
		objects_changed.emit()
		return true
	var base := int(entry["base"])
	push_history({"object_remove": base})
	remove_base_object(base, true)
	return true


func remove_base_object(base: int, announce: bool) -> void:
	object_removals[base] = true
	_invalidate_object_views()
	if announce:
		objects_changed.emit()


func valid_view_object(view: int) -> bool:
	return view >= 0 and view < object_count()


func object_history_key(view: int) -> Variant:
	if object_is_added(view):
		return "add:%d" % int(object_addition(view)["id"])
	return object_actual_index(view)


## Stable membership token for a logical group. View indices shift when a base object
## is removed or an addition is inserted, so groups store the native identity instead.
func object_group_token(view: int) -> String:
	if not valid_view_object(view):
		return ""
	if object_is_added(view):
		return "add:%d" % int(object_addition(view)["id"])
	return "base:%d" % object_actual_index(view)


func view_for_group_token(token: String) -> int:
	if token.begins_with("add:"):
		var add_id := token.substr(4).to_int()
		for addition: Dictionary in object_additions:
			if int(addition.get("id", -1)) == add_id:
				return find_object_view(addition)
		return -1
	if token.begins_with("base:"):
		var base := token.substr(5).to_int()
		if base < 0 or base >= package.objects.size() or object_removals.has(base):
			return -1
		return view_for_base(base)
	return -1


func object_group_index(uid: int) -> int:
	for index in object_groups.size():
		if int((object_groups[index] as Dictionary).get("uid", 0)) == uid:
			return index
	return -1


func object_group_by_uid(uid: int) -> Dictionary:
	var index := object_group_index(uid)
	return object_groups[index] if index >= 0 else {}


func object_group_uid_for(view: int) -> int:
	var token := object_group_token(view)
	if token.is_empty():
		return 0
	for record: Dictionary in object_groups:
		var members: Array = record.get("members", [])
		if members.has(token):
			return int(record.get("uid", 0))
	return 0


func object_group_members(uid: int) -> Array[int]:
	var views: Array[int] = []
	var record := object_group_by_uid(uid)
	if record.is_empty():
		return views
	for token: String in record.get("members", []):
		var view := view_for_group_token(token)
		if view >= 0:
			views.append(view)
	return views


func valid_object_group_name(name: String) -> bool:
	var trimmed := name.strip_edges()
	if trimmed.is_empty() or trimmed.length() > 64:
		return false
	for i in trimmed.length():
		var code := trimmed.unicode_at(i)
		if code < 32 or code > 126:
			return false
	return true


func _duplicate_object_groups() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for record: Dictionary in object_groups:
		copy.append(record.duplicate(true))
	return copy


func _commit_object_groups(next_groups: Array[Dictionary], next_uid: int) -> void:
	var before := object_groups.duplicate(true)
	var before_uid := next_group_uid
	object_groups = next_groups
	next_group_uid = next_uid
	push_history({
		"object_groups": {
			"before": before,
			"after": object_groups.duplicate(true),
			"uid_before": before_uid,
			"uid_after": next_uid,
		},
	})
	object_groups_changed.emit()


func _group_cycle_free(next_groups: Array[Dictionary], uid: int, parent_uid: int) -> bool:
	if parent_uid == 0:
		return true
	if parent_uid == uid:
		return false
	var lookup := {}
	for record: Dictionary in next_groups:
		lookup[int(record.get("uid", 0))] = int(record.get("parent_uid", 0))
	var cursor := parent_uid
	for _guard in MAX_OBJECT_GROUPS + 1:
		if cursor == 0:
			return true
		if cursor == uid:
			return false
		cursor = int(lookup.get(cursor, 0))
	return false


func add_object_group(name: String) -> int:
	if package == null:
		return -1
	if object_groups.size() >= MAX_OBJECT_GROUPS:
		fail("Too many logical groups.")
		return -1
	var trimmed := name.strip_edges()
	if trimmed.is_empty():
		trimmed = "Group %d" % next_group_uid
	if not valid_object_group_name(trimmed):
		fail("Group names are printable ASCII, 1-64 characters.")
		return -1
	var next := _duplicate_object_groups()
	var uid := next_group_uid
	next.append({"uid": uid, "name": trimmed, "parent_uid": 0, "members": [], "editor_visible": true})
	_commit_object_groups(next, uid + 1)
	return uid


func rename_object_group(uid: int, name: String) -> bool:
	var index := object_group_index(uid)
	if index < 0:
		return fail("Choose an existing group.")
	if not valid_object_group_name(name):
		return fail("Group names are printable ASCII, 1-64 characters.")
	var trimmed := name.strip_edges()
	if String(object_groups[index].get("name", "")) == trimmed:
		return true
	var next := _duplicate_object_groups()
	next[index]["name"] = trimmed
	_commit_object_groups(next, next_group_uid)
	return true


func remove_object_group(uid: int) -> bool:
	var index := object_group_index(uid)
	if index < 0:
		return fail("Choose an existing group.")
	var parent_uid := int(object_groups[index].get("parent_uid", 0))
	var next: Array[Dictionary] = []
	for record: Dictionary in object_groups:
		if int(record.get("uid", 0)) == uid:
			continue
		var entry := record.duplicate(true)
		# Children move up to the removed group's parent; no member is deleted.
		if int(entry.get("parent_uid", 0)) == uid:
			entry["parent_uid"] = parent_uid
		next.append(entry)
	_commit_object_groups(next, next_group_uid)
	return true


func set_object_group_parent(uid: int, parent_uid: int) -> bool:
	var index := object_group_index(uid)
	if index < 0:
		return fail("Choose an existing group.")
	if parent_uid != 0 and object_group_index(parent_uid) < 0:
		return fail("Choose an existing parent group or no parent.")
	if not _group_cycle_free(object_groups, uid, parent_uid):
		return fail("A group cannot be parented under itself or its own descendant.")
	if int(object_groups[index].get("parent_uid", 0)) == parent_uid:
		return true
	var next := _duplicate_object_groups()
	next[index]["parent_uid"] = parent_uid
	_commit_object_groups(next, next_group_uid)
	return true


func set_object_group_visible(uid: int, visible: bool) -> bool:
	var index := object_group_index(uid)
	if index < 0:
		return fail("Choose an existing group.")
	if bool(object_groups[index].get("editor_visible", true)) == visible:
		return true
	var next := _duplicate_object_groups()
	next[index]["editor_visible"] = visible
	_commit_object_groups(next, next_group_uid)
	return true


## Adds the given objects to a group. A native object belongs to at most one logical
## group, so a token is removed from every other group first.
func set_objects_in_group(uid: int, views: Array[int]) -> bool:
	var index := object_group_index(uid)
	if index < 0:
		return fail("Choose an existing group.")
	var tokens: Array[String] = []
	for v in views:
		var token := object_group_token(v)
		if token.is_empty():
			return fail("Selection contains an invalid object index.")
		if not tokens.has(token):
			tokens.append(token)
	if tokens.is_empty():
		return fail("Select at least one object.")
	var next := _duplicate_object_groups()
	for record: Dictionary in next:
		var members: Array = record.get("members", [])
		for token: String in tokens:
			members.erase(token)
		record["members"] = members
	var target: Array = next[index].get("members", [])
	for token: String in tokens:
		if not target.has(token):
			target.append(token)
	next[index]["members"] = target
	_commit_object_groups(next, next_group_uid)
	return true


func remove_objects_from_group(uid: int, views: Array[int]) -> bool:
	var index := object_group_index(uid)
	if index < 0:
		return fail("Choose an existing group.")
	var tokens: Array[String] = []
	for v in views:
		var token := object_group_token(v)
		if not token.is_empty():
			tokens.append(token)
	var current: Array = object_groups[index].get("members", [])
	if not tokens.any(func(token: String): return current.has(token)):
		return true
	var next := _duplicate_object_groups()
	var members: Array = next[index].get("members", [])
	for token: String in tokens:
		members.erase(token)
	next[index]["members"] = members
	_commit_object_groups(next, next_group_uid)
	return true


## Validates and installs the saved logical groups. Rejects duplicate UIDs, unknown
## parents/cycles, malformed member tokens, duplicate membership and dangling native
## references before any state is changed.
func read_object_groups(raw_groups: Variant, raw_next_uid: Variant) -> bool:
	var groups: Array[Dictionary] = []
	var max_uid := 0
	if raw_groups != null:
		if not raw_groups is Array or (raw_groups as Array).size() > MAX_OBJECT_GROUPS:
			return fail("Invalid project object groups.")
		var seen_uids := {}
		var seen_tokens := {}
		var total_members := 0
		for item in (raw_groups as Array):
			if not item is Dictionary:
				return fail("Invalid project object group record.")
			var record: Dictionary = item
			var raw_uid: Variant = record.get("uid")
			if not (raw_uid is int or raw_uid is float) or not is_finite(float(raw_uid)):
				return fail("Invalid project object group identity.")
			var uid_number := float(raw_uid)
			if uid_number <= 0.0 or uid_number != floorf(uid_number) or uid_number > 2147483647.0 or seen_uids.has(int(uid_number)):
				return fail("Invalid project object group identity.")
			var uid := int(uid_number)
			seen_uids[uid] = true
			max_uid = maxi(max_uid, uid)
			var name := String(record.get("name", ""))
			if not valid_object_group_name(name):
				return fail("Invalid project object group name.")
			var raw_parent: Variant = record.get("parent_uid", 0)
			if not (raw_parent is int or raw_parent is float) or not is_finite(float(raw_parent)):
				return fail("Invalid project object group parent.")
			var parent_uid := int(float(raw_parent))
			if parent_uid < 0 or (parent_uid != 0 and parent_uid == uid):
				return fail("Invalid project object group parent.")
			var members: Array[String] = []
			var raw_members: Variant = record.get("members", [])
			if not raw_members is Array:
				return fail("Invalid project object group members.")
			for member in (raw_members as Array):
				var token := String(member)
				var valid_token := false
				if token.begins_with("base:"):
					var base_text := token.substr(5)
					valid_token = base_text.is_valid_int() and str(base_text.to_int()) == base_text and base_text.to_int() >= 0 and base_text.to_int() < package.objects.size()
				elif token.begins_with("add:"):
					var add_text := token.substr(4)
					if add_text.is_valid_int() and str(add_text.to_int()) == add_text:
						var add_id := add_text.to_int()
						for addition: Dictionary in object_additions:
							if int(addition.get("id", -1)) == add_id:
								valid_token = true
								break
				if not valid_token or seen_tokens.has(token):
					return fail("Invalid or duplicate project object group member.")
				seen_tokens[token] = true
				members.append(token)
				total_members += 1
			if total_members > MAX_GROUP_MEMBERS:
				return fail("Too many project object group members.")
			groups.append({
				"uid": uid,
				"name": name.strip_edges(),
				"parent_uid": parent_uid,
				"members": members,
				"editor_visible": bool(record.get("editor_visible", true)),
			})
		for record: Dictionary in groups:
			var parent_uid := int(record.get("parent_uid", 0))
			if parent_uid != 0 and not seen_uids.has(parent_uid):
				return fail("Project object group references a missing parent.")
			if not _group_cycle_free(groups, int(record.get("uid", 0)), parent_uid):
				return fail("Project object group parent graph contains a cycle.")
	var next_uid: int = max_uid + 1
	if raw_next_uid != null and (raw_next_uid is int or raw_next_uid is float) and is_finite(float(raw_next_uid)):
		var candidate := int(float(raw_next_uid))
		if candidate <= 0 or float(candidate) != float(raw_next_uid):
			return fail("Invalid project next object group identity.")
		next_uid = maxi(next_uid, candidate)
	object_groups = groups
	next_group_uid = next_uid
	object_groups_changed.emit()
	return true


static func addition_history_id(key: Variant) -> int:
	if key is String and String(key).begins_with("add:"):
		return String(key).substr(4).to_int()
	return int(key)


func set_object_transform(view: int, transform: Transform3D) -> void:
	if object_is_added(view):
		var addition := object_addition(view)
		addition["transform"] = transform
		object_moved.emit(view)
		return
	var base := object_actual_index(view)
	if package.objects[base]["transform"] == transform:
		object_edits.erase(base)
	else:
		object_edits[base] = {"basis": transform.basis, "position": transform.origin}
	object_moved.emit(view)


func set_object_edit(base: int, transform: Transform3D) -> void:
	if package.objects[base]["transform"] == transform:
		object_edits.erase(base)
	else:
		object_edits[base] = {"basis": transform.basis, "position": transform.origin}
	object_moved.emit(base)


func object_export_edits() -> Dictionary:
	var result := {}
	for base: int in object_edits:
		result[base] = Transform3D(object_edits[base]["basis"], object_edits[base]["position"])
	return result


func set_object_label(view: int, new_label: String) -> bool:
	if not _admit_document_mutation("changing object labels"):
		return false
	if not valid_view_object(view) or not valid_object_label(new_label):
		return fail("Select a valid object with an ASCII label of at most 128 characters.")
	var before := object_label(view)
	if before == new_label:
		return true
	var key: Variant = object_history_key(view)
	push_history({"object_label": key, "before": before, "after": new_label})
	apply_object_label(key, new_label)
	return true


func set_sound_point_label(view: int, new_label: String) -> bool:
	if not _admit_document_mutation("changing sound point labels"):
		return false
	if not valid_view_object(view):
		return fail("Select an existing %s sound point first." % SOUND_POINT_ODF)
	if not object_is_sound_point(view):
		return fail("Object #%d (%s) is not a %s sound point. Use Object Label for ordinary object names." % [
			view, object_odf(view), SOUND_POINT_ODF])
	if sound_point(new_label).is_empty():
		return fail("Invalid VRV sound point label syntax.")
	return set_object_label(view, new_label)


func set_base_object_label(base: int, new_label: String) -> void:
	if String(package.objects[base].get("label", "")) == new_label:
		object_label_edits.erase(base)
	else:
		object_label_edits[base] = new_label


func apply_object_label(key: Variant, new_label: String) -> void:
	if key is int and key >= 0 and key < package.objects.size():
		set_base_object_label(int(key), new_label)
		object_moved.emit(view_for_base(int(key)))
		return
	var target_id := addition_history_id(key)
	for addition in object_additions:
		if int(addition["id"]) == target_id:
			addition["label"] = new_label
			object_moved.emit(find_object_view(addition))
			return


func apply_object_transform(key: Variant, transform: Transform3D) -> void:
	if key is int and key >= 0 and key < package.objects.size():
		if package.objects[key]["transform"] == transform:
			object_edits.erase(key)
		else:
			object_edits[key] = {"basis": transform.basis, "position": transform.origin}
		object_moved.emit(view_for_base(int(key)))
		return
	var target_id := addition_history_id(key)
	for addition in object_additions:
		if int(addition["id"]) == target_id:
			addition["transform"] = transform
			object_moved.emit(find_object_view(addition))
			return


func view_for_base(base: int) -> int:
	var entries := object_entries()
	for view in entries.size():
		if int(entries[view].get("base", -1)) == base:
			return view
	return -1


func find_object_view(addition: Dictionary) -> int:
	var entries := object_entries()
	for view in entries.size():
		if entries[view].has("added") and object_additions[int(entries[view]["added"])] == addition:
			return view
	return -1


func valid_object_position(position: Vector3) -> bool:
	var terrain := package.terrain
	var minimum := Vector2(terrain.origin) * terrain.SPACING
	var maximum := minimum + Vector2(terrain.dimensions - Vector2i.ONE) * terrain.SPACING
	return position.is_finite() and absf(position.y) <= MAX_EDITOR_ABS_HEIGHT and position.x >= minimum.x and position.x <= maximum.x and position.z >= minimum.y and position.z <= maximum.y


func preview_slope_plane(center: Vector2i, radius_m: float, height: float, grade: Vector2) -> bool:
	var terrain := package.terrain
	var bounds := Rect2i(Vector2i.ZERO, terrain.dimensions)
	if not _admit_tool_preview("slope") or not bounds.has_point(center) or not grade.is_finite() or not is_finite(height):
		return fail("Finish the current gesture or choose a finite slope anchored inside the map.")
	var region := brush_region(Vector2(center), radius_m)
	if not region.has_area():
		return fail("Choose a valid slope radius.")
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var values := {}
	var native_sample := PackedFloat32Array([0.0])
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var offset := Vector2(Vector2i(x, z) - center) * Terrain.SPACING
			if offset.length_squared() > radius_m * radius_m:
				continue
			var value := snappedf(height + offset.dot(grade), package.granularity)
			if not is_finite(value) or absf(value) > limit:
				return fail("The slope plane exceeds the terrain height range.")
			var index := z * terrain.dimensions.x + x
			native_sample[0] = value
			if native_sample[0] != preview_before.get(index, terrain.heights[index]):
				values[index] = native_sample[0]
	return show_preview(values, {}, "slope")


func preview_slope_shape(params: Dictionary, batch := {}) -> bool:
	## Advanced sculptor preview: every batch instance evaluates deterministically
	## against the heights before the batch, then the merged result goes through
	## the shared preview/bake pipeline (one undo step per apply).
	if not _admit_tool_preview("slope"):
		return fail("Finish the current gesture or preview before shaping terrain.")
	var terrain := package.terrain
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var checked_params := params.duplicate()
	checked_params["max_abs_height"] = limit
	var built := SlopeShapes.instances_checked(checked_params, batch)
	if not String(built["error"]).is_empty():
		return fail(String(built["error"]))
	var values := {}
	var baseline := terrain.heights.duplicate()
	if has_preview():
		for index: int in preview_before:
			baseline[index] = float(preview_before[index])
	for instance: Dictionary in built["instances"]:
		var shaped: Dictionary = SlopeShapes.evaluate(instance, terrain.dimensions, terrain.origin, baseline)
		if not String(shaped["error"]).is_empty():
			return fail(shaped["error"])
		for index in shaped["values"]:
			values[index] = shaped["values"][index]
	if values.is_empty():
		return fail("The shape covers no terrain samples. Check start, end, width and masks.")
	var native_sample := PackedFloat32Array([0.0])
	for index in values:
		var value := float(values[index])
		if not is_finite(value) or absf(value) > limit:
			return fail("The shape exceeds the terrain height range.")
		native_sample[0] = value
		values[index] = native_sample[0]
	return show_preview(values, {}, "slope")


## Preview baseline for read-only VRV shape evaluation. With no active
## preview this is the live terrain array itself (VrvShapes never mutates
## its input: smooth copies before blurring, rough/relief only read), so a
## preview click costs zero full-terrain copies. With an active preview a
## copy carries the preview overlay exactly as before.
func _vrv_preview_baseline(_region: Rect2i) -> PackedFloat32Array:
	if not has_preview():
		return package.terrain.heights
	var baseline := package.terrain.heights.duplicate()
	for index: int in preview_before:
		baseline[index] = float(preview_before[index])
	return baseline

func preview_vrv_shape(op: String, params: Dictionary, region: Rect2i = Rect2i()) -> bool:
	if not _admit_tool_preview("vrv"):
		return fail("Finish the current gesture or preview before shaping terrain.")
	var terrain := package.terrain
	var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
	var strength := clampi(int(params.get("strength", 35)), 0, 100)
	var grain_m := clampi(int(params.get("grain_m", 16)), 2, 64)
	# Repeated Preview must evaluate against the committed surface, never
	# against the currently displayed preview. Otherwise each click compounds
	# displacement from the previous evaluation.
	# NS16 C2 (T-224): with no active preview the baseline is the live
	# terrain array itself (VrvShapes never mutates its input), so a
	# preview costs zero full-terrain copies; the copy+overlay path is
	# retained only while a preview is active.
	var baseline := _vrv_preview_baseline(region)
	var values: Dictionary = {}
	match op:
		"smooth":
			values = VrvShapes.smooth(baseline, terrain.dimensions, region, strength, grain_m, package.granularity, limit)
		"rough_plus", "rough_minus":
			values = VrvShapes.rough(
				baseline, terrain.dimensions, terrain.origin, region,
				strength, grain_m,
				clampi(int(params.get("softness", 50)), 0, 100),
				clampi(int(params.get("contrast", 35)), 0, 100),
				int(params.get("seed", 1)),
				1 if op == "rough_plus" else -1,
				String(params.get("symmetry", "none")),
				package.granularity, limit
			)
		"relief_plus", "relief_minus":
			values = VrvShapes.relief(baseline, terrain.dimensions, region, strength, 1 if op == "relief_plus" else -1, package.granularity, limit)
		_:
			return fail("Unsupported VRV terrain shape operation.")
	if values.is_empty():
		return fail("The selected VRV shape produced no height changes.")
	return show_preview(values, {}, "vrv")


func mirror_heights(direction: int) -> int:
	if not _admit_document_mutation("mirroring terrain"):
		return -1
	if direction not in MirrorDirection.values():
		fail("Choose a supported mirror direction.")
		return -1
	var terrain := package.terrain
	var size := terrain.dimensions
	var half := size / 2
	var region: Rect2i
	match direction:
		MirrorDirection.MIN_X_TO_MAX_X:
			region = Rect2i(half.x, 0, size.x - half.x, size.y)
		MirrorDirection.MAX_X_TO_MIN_X:
			region = Rect2i(0, 0, half.x, size.y)
		MirrorDirection.MIN_Z_TO_MAX_Z:
			region = Rect2i(0, half.y, size.x, size.y - half.y)
		MirrorDirection.MAX_Z_TO_MIN_Z:
			region = Rect2i(0, 0, size.x, half.y)
	var across_x := direction == MirrorDirection.MIN_X_TO_MAX_X or direction == MirrorDirection.MAX_X_TO_MIN_X
	var before := {}
	var after := {}
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var index := z * size.x + x
			var opposite := z * size.x + size.x - 1 - x if across_x else (size.y - 1 - z) * size.x + x
			if terrain.heights[index] != terrain.heights[opposite]:
				if absf(terrain.heights[opposite]) > MAX_EDITOR_ABS_HEIGHT:
					fail("The source half contains a sample outside the editable height range.")
					return -1
				before[index] = terrain.heights[index]
				after[index] = terrain.heights[opposite]
	if not after.is_empty():
		apply(after)
		record_change(before, after)
	return after.size()


func has_preview() -> bool:
	return not preview_after.is_empty() or not package.terrain.material_previews.is_empty()


## A composition can be logically active while its buffer is empty (e.g. a
## default-zero mask composes to nothing). Ownership survives that state, so
## admission checks use this predicate instead of has_preview() alone: an
## empty composition must never be silently captured by another tool.
func has_active_preview_context() -> bool:
	if package == null:
		return false
	return has_preview() or _sculpt_composition_active or _color_composition_active or _grayscale_mask_active


func valid_preview(values: Dictionary, materials: Dictionary) -> bool:
	var terrain := package.terrain
	for index: Variant in values:
		var value: Variant = values[index]
		if not index is int or index < 0 or index >= terrain.heights.size() or not (value is float or value is int) or not is_finite(value) or absf(value) > MAX_EDITOR_ABS_HEIGHT:
			return false
	for layer: Variant in materials:
		if layer not in [Terrain.Layer.COLOR, Terrain.Layer.TILES] or not materials[layer] is Dictionary:
			return false
		var tiles: bool = layer == Terrain.Layer.TILES
		var limit := terrain.block_offsets.size() - 1 if tiles else terrain.heights.size()
		for index: Variant in materials[layer]:
			var value: Variant = materials[layer][index]
			if not index is int or index < 0 or index >= limit or not value is int or value < 0 or value > (0xffff if tiles else 0xffffff):
				return false
			if tiles and (value & 0xfff0) != (terrain.committed_material_value(layer, index) & 0xfff0):
				return false
	return true


func mask_grayscale_domain() -> String:
	return _grayscale_domain if _grayscale_mask_active else ""


func mask_grayscale_uid() -> int:
	return _grayscale_uid if _grayscale_mask_active else -1


## Gray View identity (which mask is displayed) and the visualization snapshot
## captured on entry have different lifetimes: switching the Gray domain
## replaces the former and must keep the latter until the session ends.
func _reset_grayscale_view_state() -> void:
	_grayscale_mask_active = false
	_grayscale_domain = ""
	_grayscale_uid = -1


func _reset_grayscale_restore_state() -> void:
	_grayscale_restore_owner = ""
	_grayscale_restore_values = {}
	_grayscale_restore_materials = {}
	_grayscale_restore_color = false
	_grayscale_restore_sculpt = false


func _reset_grayscale_state() -> void:
	_reset_grayscale_view_state()
	_reset_grayscale_restore_state()


func _grayscale_layer_index(domain: String) -> int:
	if domain == "color":
		var index := color_index_by_uid(active_color_uid)
		if index < 0 or not ((color_layers[index] as Dictionary).get("mask", null) is Dictionary):
			return -1
		return index
	if domain == "sculpt":
		var index_sculpt := sculpt_index_by_uid(active_sculpt_uid)
		if index_sculpt < 0 or not ((sculpt_layers[index_sculpt] as Dictionary).get("mask", null) is Dictionary):
			return -1
		return index_sculpt
	return -1


## Editor-only mask visualization. Entering from a compatible layer composition
## snapshots that visualization for the symmetric COMPOSED -> GRAY -> COMPOSED
## transition; foreign tool previews are never captured.
func show_mask_grayscale(domain: String) -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before showing mask grayscale.")
	var index := _grayscale_layer_index(domain)
	if index < 0:
		return fail("Select a layer with a mask for this grayscale domain.")
	var continuing := _grayscale_mask_active
	var refreshing := continuing and _grayscale_domain == domain
	if not refreshing and has_active_preview_context() and preview_owner != "mask_grayscale":
		if preview_owner != "color" and preview_owner != "sculpt":
			return fail("Cancel the foreign preview before showing mask grayscale.")
		# clear_preview() releases the whole grayscale state, so the snapshot of
		# the compatible composition is captured in locals first and published
		# back once the previous buffers are gone.
		var restore_owner := preview_owner
		var restore_values: Dictionary = preview_after.duplicate(true)
		var restore_materials := {}
		for layer: int in package.terrain.material_previews:
			restore_materials[layer] = (package.terrain.material_previews[layer] as Dictionary).duplicate(true)
		var restore_color := _color_composition_active or _color_live_preview
		var restore_sculpt := _sculpt_composition_active or _sculpt_live_preview
		clear_preview()
		_grayscale_restore_owner = restore_owner
		_grayscale_restore_values = restore_values
		_grayscale_restore_materials = restore_materials
		_grayscale_restore_color = restore_color
		_grayscale_restore_sculpt = restore_sculpt
	elif not refreshing and not continuing:
		# A fresh session from no composition at all has nothing to restore. A
		# running session only switches which mask it displays, so the snapshot of
		# the visualization the user entered from must survive the switch.
		_reset_grayscale_state()
	var terrain := package.terrain
	var count := terrain.heights.size()
	var overlay := PackedByteArray()
	overlay.resize(count)
	if domain == "color":
		var mask: Dictionary = (color_layers[index] as Dictionary)["mask"]
		var samples: Dictionary = mask["samples"]
		var enabled := bool(mask["enabled"])
		var default_value := clampf(float(mask["default"]), 0.0, 1.0) if enabled else 1.0
		overlay.fill(clampi(int(roundf(default_value * 255.0)), 0, 255))
		if enabled:
			for key: Variant in samples:
				if not key is int:
					continue
				var i := int(key)
				if i < 0 or i >= count:
					continue
				overlay[i] = _grayscale_overlay_value(domain, index, i)
	else:
		var layer_data: Dictionary = sculpt_layers[index]
		var mask_data: Variant = layer_data.get("mask", null)
		var enabled_sculpt := mask_data is Dictionary and bool((mask_data as Dictionary).get("enabled", true))
		var default_sculpt := 1.0
		var samples_sculpt: Dictionary = {}
		if enabled_sculpt:
			var sculpt_mask := mask_data as Dictionary
			default_sculpt = clampf(float(sculpt_mask.get("default", 0.0)), 0.0, 1.0)
			samples_sculpt = sculpt_mask.get("samples", {})
		overlay.fill(clampi(int(roundf(default_sculpt * 255.0)), 0, 255))
		if enabled_sculpt:
			for key: Variant in samples_sculpt:
				if not key is int:
					continue
				var i := int(key)
				if i < 0 or i >= count:
					continue
				overlay[i] = _grayscale_overlay_value(domain, index, i)
	if not show_preview({}, {}, "mask_grayscale"):
		return false
	terrain.set_grayscale_overlay(overlay)
	materials_changed.emit(Rect2i(0, 0, terrain.dimensions.x, terrain.dimensions.y), Terrain.Layer.COLOR)
	_grayscale_domain = domain
	_grayscale_uid = int((color_layers[index] if domain == "color" else sculpt_layers[index])["uid"])
	return true


## The overlay byte for one sample of the displayed mask, with the same
## quantization as the full rebuild. Shared by the full and incremental paths so
## both always agree.
func _grayscale_overlay_value(domain: String, layer_index: int, sample_index: int) -> int:
	if domain == "color":
		var mask: Dictionary = (color_layers[layer_index] as Dictionary)["mask"]
		if not bool(mask["enabled"]):
			return 255
		var default_value := clampf(float(mask["default"]), 0.0, 1.0)
		var samples: Dictionary = mask["samples"]
		return clampi(int(roundf(clampf(float(samples.get(sample_index, default_value)), 0.0, 1.0) * 255.0)), 0, 255)
	var layer_data: Dictionary = sculpt_layers[layer_index]
	var mask_data: Variant = layer_data.get("mask", null)
	if not (mask_data is Dictionary) or not bool((mask_data as Dictionary).get("enabled", true)):
		return 255
	var sculpt_mask := mask_data as Dictionary
	var default_sculpt := clampf(float(sculpt_mask.get("default", 0.0)), 0.0, 1.0)
	var samples_sculpt: Dictionary = sculpt_mask.get("samples", {})
	return clampi(int(roundf(clampf(float(samples_sculpt.get(sample_index, default_sculpt)), 0.0, 1.0) * 255.0)), 0, 255)


## Incremental gray-view refresh: recompute only the samples a mask dab changed
## and repaint only their bounding rectangle. This is a visualization update; it
## never touches the document, the edit journal, the composition or Undo.
func _refresh_grayscale_indices(domain: String, indices: Array[int]) -> void:
	if not _grayscale_mask_active or _grayscale_domain != domain or package == null or indices.is_empty():
		return
	var terrain := package.terrain
	var overlay := terrain.grayscale_overlay
	var index := _grayscale_layer_index(domain)
	if index < 0 or overlay.size() != terrain.heights.size():
		_refresh_grayscale_after_mutation()
		return
	var width := terrain.dimensions.x
	var size := overlay.size()
	var min_x := width
	var min_y := terrain.dimensions.y
	var max_x := -1
	var max_y := -1
	# Hoist the mask lookups out of the per-sample loop: a brush dab can touch
	# thousands of samples and the dictionary walk would dominate the update.
	if domain == "color":
		var color_mask: Dictionary = (color_layers[index] as Dictionary)["mask"]
		var enabled := bool(color_mask["enabled"])
		var default_value := clampf(float(color_mask["default"]), 0.0, 1.0) if enabled else 1.0
		var samples: Dictionary = color_mask["samples"]
		for i: int in indices:
			if i < 0 or i >= size:
				continue
			var value := 1.0
			if enabled:
				value = clampf(float(samples.get(i, default_value)), 0.0, 1.0)
			overlay[i] = clampi(int(roundf(value * 255.0)), 0, 255)
			var x := i % width
			var y := i / width
			if x < min_x: min_x = x
			if x > max_x: max_x = x
			if y < min_y: min_y = y
			if y > max_y: max_y = y
	else:
		var sculpt_mask: Variant = (sculpt_layers[index] as Dictionary).get("mask", null)
		var enabled_sculpt := sculpt_mask is Dictionary and bool((sculpt_mask as Dictionary).get("enabled", true))
		var default_sculpt := clampf(float((sculpt_mask as Dictionary).get("default", 0.0)), 0.0, 1.0) if enabled_sculpt else 1.0
		var samples_sculpt: Dictionary = (sculpt_mask as Dictionary).get("samples", {}) if enabled_sculpt else {}
		for i: int in indices:
			if i < 0 or i >= size:
				continue
			var value := 1.0
			if enabled_sculpt:
				value = clampf(float(samples_sculpt.get(i, default_sculpt)), 0.0, 1.0)
			overlay[i] = clampi(int(roundf(value * 255.0)), 0, 255)
			var x := i % width
			var y := i / width
			if x < min_x: min_x = x
			if x > max_x: max_x = x
			if y < min_y: min_y = y
			if y > max_y: max_y = y
	if max_x < min_x:
		return
	terrain.grayscale_revision += 1
	materials_changed.emit(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1), Terrain.Layer.COLOR)


## Restore the visualization active before Gray View. Composed layer views are
## recomposed from current layer data, so mask edits made in Gray View show up.
func exit_mask_grayscale() -> String:
	if not _grayscale_mask_active:
		return preview_owner
	var restore_owner := _grayscale_restore_owner
	var gray_domain := _grayscale_domain
	var restore_color := _grayscale_restore_color
	var restore_sculpt := _grayscale_restore_sculpt
	var restore_values := _grayscale_restore_values.duplicate(true)
	var restore_materials := _grayscale_restore_materials.duplicate(true)
	clear_preview()
	_reset_grayscale_state()
	if restore_owner == "color" and restore_color and not color_layers.is_empty():
		color_preview()
	elif restore_owner == "sculpt" and restore_sculpt and not sculpt_layers.is_empty():
		var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
		var values := Sculpt.compose(base_heights, sculpt_layers, limit, edits)
		if values.is_empty():
			_mark_empty_sculpt_composition()
		else:
			show_preview(values, {}, "sculpt")
	elif not restore_owner.is_empty() and not restore_values.is_empty():
		show_preview(restore_values, restore_materials, restore_owner)
	elif not restore_materials.is_empty():
		show_preview({}, restore_materials, restore_owner)
	elif gray_domain == "color" and not color_layers.is_empty():
		color_preview()
	elif gray_domain == "sculpt" and not sculpt_layers.is_empty():
		var limit := minf(MAX_EDITOR_ABS_HEIGHT, package.granularity * 32000.0)
		var values := Sculpt.compose(base_heights, sculpt_layers, limit, edits)
		if values.is_empty():
			_mark_empty_sculpt_composition()
		else:
			show_preview(values, {}, "sculpt")
	preview_state_changed.emit()
	return preview_owner if has_active_preview_context() else ""


func _refresh_grayscale_after_mutation() -> void:
	if not _grayscale_mask_active:
		return
	var domain := _grayscale_domain
	if not show_mask_grayscale(domain):
		exit_mask_grayscale()


func document_id_source_revision() -> String:
	if package == null:
		return ""
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	context.update(JSON.stringify(package.files).to_utf8_buffer())
	return context.finish().hex_encode()


func show_preview(values: Dictionary, materials := {}, owner := "", strict_owner := false) -> bool:
	var admitted := _admit_tool_preview(owner) if strict_owner else _admit_preview_request(owner)
	if not admitted:
		return fail("The current gesture or preview owner refuses this preview.")
	# Hot path: Shader/Node previews refresh their own owned region repeatedly.
	# Applying only the old-vs-new diff (with validation folded into the same
	# pass) avoids restoring the previous preview and re-applying the whole map
	# twice per slider move.
	if owner in ["shader", "node"] and preview_owner == owner and not _grayscale_mask_active:
		return _show_owned_preview_in_place(values, materials, owner)
	if not valid_preview(values, materials):
		return fail("Invalid terrain preview.")
	# Gray View refreshes its own buffers through this path. The internal buffer
	# swap must not destroy the session snapshot it is rendering from, so the
	# restore context is carried across the clear and republished afterwards.
	var keep_grayscale_restore := owner == "mask_grayscale"
	var restore_owner := _grayscale_restore_owner
	var restore_values := _grayscale_restore_values
	var restore_materials := _grayscale_restore_materials
	var restore_color := _grayscale_restore_color
	var restore_sculpt := _grayscale_restore_sculpt
	clear_preview()
	if keep_grayscale_restore:
		_grayscale_restore_owner = restore_owner
		_grayscale_restore_values = restore_values
		_grayscale_restore_materials = restore_materials
		_grayscale_restore_color = restore_color
		_grayscale_restore_sculpt = restore_sculpt
	error = ""
	preview_owner = owner
	preview_source_revision = document_id_source_revision()
	preview_sculpt_revision = sculpt_revision if owner == "sculpt" else -1
	preview_generation += 1
	_grayscale_mask_active = owner == "mask_grayscale"
	_sculpt_composition_active = owner == "sculpt"
	var terrain := package.terrain
	var native_sample := PackedFloat32Array([0.0])
	for index: int in values:
		native_sample[0] = values[index]
		if native_sample[0] != terrain.heights[index]:
			preview_before[index] = terrain.heights[index]
			preview_after[index] = native_sample[0]
	for layer: int in materials:
		var changes := {}
		for index: int in materials[layer]:
			if materials[layer][index] != terrain.committed_material_value(layer, index):
				changes[index] = materials[layer][index]
		if not changes.is_empty():
			terrain.material_previews[layer] = changes
	apply(preview_after, false)
	for layer: int in terrain.material_previews:
		refresh_materials(layer, terrain.material_previews[layer])
	return true


func _show_owned_preview_in_place(values: Dictionary, materials: Dictionary, owner: String) -> bool:
	var terrain := package.terrain
	var size := terrain.heights.size()
	var dimensions := terrain.dimensions
	var old_after: Dictionary = preview_after
	var old_before: Dictionary = preview_before
	var new_before := {}
	var new_after := {}
	var height_diff := {}
	var height_low := dimensions
	var height_high := Vector2i.ZERO
	var old_hits := 0
	# Validate and build the new sparse maps in one pass before mutating anything.
	for index_v in values:
		if not index_v is int:
			return fail("Invalid terrain preview.")
		var index: int = index_v
		var value_v: Variant = values[index_v]
		if index < 0 or index >= size or not (value_v is float or value_v is int) or not is_finite(float(value_v)) or absf(float(value_v)) > MAX_EDITOR_ABS_HEIGHT:
			return fail("Invalid terrain preview.")
		var new_val := float(value_v)
		var had_old := old_after.has(index)
		if had_old:
			old_hits += 1
		var committed: float = float(old_before[index]) if had_old else float(terrain.heights[index])
		var old_val: float = float(old_after[index]) if had_old else committed
		if new_val != committed:
			new_before[index] = committed
			new_after[index] = new_val
		if new_val != old_val:
			height_diff[index] = new_val
			var point := Vector2i(index % dimensions.x, index / dimensions.x)
			height_low = height_low.min(point)
			height_high = height_high.max(point)
	# Only touched-region previews commonly carry the same key set; skip the
	# removal scan when every previous key was visited above.
	if old_hits < old_after.size():
		for index_v in old_after:
			var index: int = index_v
			if values.has(index):
				continue
			var committed: float = float(old_before[index]) if old_before.has(index) else float(terrain.heights[index])
			if float(old_after[index]) != committed:
				height_diff[index] = committed
				var point := Vector2i(index % dimensions.x, index / dimensions.x)
				height_low = height_low.min(point)
				height_high = height_high.max(point)
	var new_material_previews := {}
	var material_diff := {}
	var material_regions := {}
	for layer_v in materials:
		if not layer_v is int or not (layer_v in [Terrain.Layer.COLOR, Terrain.Layer.TILES]) or not materials[layer_v] is Dictionary:
			return fail("Invalid terrain preview.")
	for layer_v in [Terrain.Layer.COLOR, Terrain.Layer.TILES]:
		var layer: int = layer_v
		var incoming: Dictionary = materials.get(layer, {}) if materials.has(layer) else {}
		var old_map: Dictionary = terrain.material_previews.get(layer, {}) if terrain.material_previews.get(layer, null) is Dictionary else {}
		if incoming.is_empty() and old_map.is_empty():
			continue
		var limit := terrain.block_offsets.size() - 1 if layer == Terrain.Layer.TILES else size
		var max_word := 0xffff if layer == Terrain.Layer.TILES else 0xffffff
		var extent := Vector2i.ONE * (Terrain.BLOCK if layer == Terrain.Layer.TILES else 1)
		var new_map := {}
		var diff := {}
		var map_low := dimensions
		var map_high := Vector2i.ZERO
		var old_map_hits := 0
		for index_v in incoming:
			if not index_v is int:
				return fail("Invalid terrain preview.")
			var index: int = index_v
			var value_v: Variant = incoming[index_v]
			if index < 0 or index >= limit or not value_v is int or int(value_v) < 0 or int(value_v) > max_word:
				return fail("Invalid terrain preview.")
			var committed_word: int = terrain.committed_material_value(layer, index)
			if layer == Terrain.Layer.TILES and (int(value_v) & 0xfff0) != (committed_word & 0xfff0):
				return fail("Invalid terrain preview.")
			var new_word := int(value_v)
			if new_word != committed_word:
				new_map[index] = new_word
			var had_old := old_map.has(index)
			if had_old:
				old_map_hits += 1
			var old_word: int = int(old_map[index]) if had_old else committed_word
			if new_word != old_word:
				diff[index] = new_word
				var point := terrain.block_origin(index) if layer == Terrain.Layer.TILES else terrain.sample_at(index)
				map_low = map_low.min(point)
				map_high = map_high.max(point + extent)
		if old_map_hits < old_map.size():
			for index_v in old_map:
				var index: int = index_v
				if incoming.has(index):
					continue
				var committed_word: int = terrain.committed_material_value(layer, index)
				if int(old_map[index_v]) != committed_word:
					diff[index] = committed_word
					var point := terrain.block_origin(index) if layer == Terrain.Layer.TILES else terrain.sample_at(index)
					map_low = map_low.min(point)
					map_high = map_high.max(point + extent)
		if not new_map.is_empty():
			new_material_previews[layer] = new_map
		if not diff.is_empty():
			material_diff[layer] = diff
			material_regions[layer] = Rect2i(map_low, map_high - map_low)
	error = ""
	preview_owner = owner
	preview_source_revision = document_id_source_revision()
	preview_sculpt_revision = -1
	preview_generation += 1
	_grayscale_mask_active = false
	_sculpt_composition_active = false
	_color_composition_active = false
	_reset_grayscale_state()
	preview_before = new_before
	preview_after = new_after
	terrain.material_previews = new_material_previews
	if not height_diff.is_empty():
		for index_v in height_diff:
			terrain.heights[int(index_v)] = float(height_diff[index_v])
		terrain_changed.emit(Rect2i(height_low, height_high - height_low + Vector2i.ONE))
	for layer_v in material_diff:
		materials_changed.emit(material_regions[int(layer_v)], int(layer_v))
	return true

func clear_preview() -> void:
	preview_generation += 1
	var had_overlay := package != null and package.terrain.grayscale_active
	if had_overlay:
		package.terrain.clear_grayscale_overlay()
	var heights := preview_before
	preview_before = {}
	preview_after = {}
	preview_owner = ""
	_color_composition_active = false
	_sculpt_composition_active = false
	# Full grayscale reset: the packed overlay is gone, so the domain, UID and
	# every restore snapshot kept for the COMPOSED -> GRAY -> COMPOSED round trip
	# must be released together.
	_reset_grayscale_state()
	preview_source_revision = ""
	preview_sculpt_revision = -1
	var materials := package.terrain.material_previews
	package.terrain.material_previews = {}
	apply(heights, false)
	for layer: int in materials:
		refresh_materials(layer, materials[layer])
	if had_overlay and package != null:
		var terrain := package.terrain
		materials_changed.emit(Rect2i(0, 0, terrain.dimensions.x, terrain.dimensions.y), Terrain.Layer.COLOR)


func bake_preview(staged_layers: Array = [], staged_uids: Array[int] = [], required_owner := "", consume_shader_uid := 0) -> bool:
	if package == null or has_active_edit_gesture():
		return fail("Finish the current edit gesture before baking.")
	if not required_owner.is_empty() and preview_owner != required_owner:
		return fail("This preview belongs to another tool.")
	if not has_preview():
		return fail("Create a terrain preview before baking.")
	if _grayscale_mask_active:
		return fail("Exit Grayscale Mask View before baking.")
	if shader_solo_uid != 0 and preview_owner == "shader":
		return fail("Exit Solo before baking: Bake consumes every layer, but the solo preview contains only one.")
	var terrain := package.terrain
	var materials := terrain.material_previews
	if not valid_preview(preview_after, materials):
		return fail("Invalid terrain preview.")
	var commit_layers := false
	var before_layers: Array = []
	var after_layers: Array = []
	var before_uids: Array[int] = []
	var after_uids: Array[int] = []
	var before_next_uid := next_layer_id
	var local_next_uid := before_next_uid
	if not staged_layers.is_empty():
		var graph := Graph.new()
		if not graph.validate_stack(staged_layers):
			return fail(graph.error)
		ensure_layer_uids()
		before_layers = _normalized_layer_stack(layers)
		before_uids = layer_uids.duplicate()
		before_next_uid = next_layer_id
		local_next_uid = before_next_uid
		for uid in before_uids:
			local_next_uid = maxi(local_next_uid, uid + 1)
		after_layers = _normalized_layer_stack(staged_layers)
		if staged_uids.size() == after_layers.size():
			var seen := {}
			for uid in staged_uids:
				var clean_uid := int(uid)
				if clean_uid <= 0 or seen.has(clean_uid):
					clean_uid = local_next_uid
					local_next_uid += 1
				seen[clean_uid] = true
				after_uids.append(clean_uid)
				local_next_uid = maxi(local_next_uid, clean_uid + 1)
		else:
			for i in after_layers.size():
				if i < before_uids.size():
					after_uids.append(before_uids[i])
				else:
					after_uids.append(local_next_uid)
					local_next_uid += 1
		commit_layers = (before_layers != after_layers or before_uids != after_uids)
		if not commit_layers:
			local_next_uid = before_next_uid
	var after := preview_after
	var history := {"before": preview_before, "after": after, "materials": {}}
	var shader_before := _shader_snapshot()
	var shader_after: Array = shader_before
	if consume_shader_uid > 0 and preview_owner == "shader":
		var consume_index := shader_layer_index(consume_shader_uid)
		if consume_index >= 0:
			shader_after = _shader_snapshot()
			(shader_after[consume_index] as Dictionary)["enabled"] = false
			if shader_after == shader_before:
				shader_after = shader_before
	if shader_after != shader_before:
		history["shader_layers_before"] = shader_before.duplicate(true)
		history["shader_layers_after"] = shader_after.duplicate(true)
		history["shader_layers_uid_before"] = next_shader_uid
		history["shader_layers_uid_after"] = next_shader_uid
	if commit_layers:
		history["layers_before"] = before_layers.duplicate(true)
		history["layers_after"] = after_layers.duplicate(true)
		history["uids_before"] = before_uids.duplicate()
		history["uids_after"] = after_uids.duplicate()
		history["next_uid_before"] = before_next_uid
		history["next_uid_after"] = local_next_uid
	terrain.material_previews = {}
	for layer: int in materials:
		var previous := {}
		for index: int in materials[layer]:
			previous[index] = terrain.committed_material_value(layer, index)
		history["materials"][layer] = {"before": previous, "after": materials[layer]}
	preview_before = {}
	preview_after = {}
	preview_owner = ""
	preview_source_revision = ""
	preview_sculpt_revision = -1
	preview_generation += 1
	push_history(history)
	apply_channels(after, materials)
	if commit_layers:
		next_layer_id = local_next_uid
		_apply_procedural_layers(after_layers, after_uids, -1)
	if shader_after != shader_before:
		_apply_shader_layers(shader_after)
	preview_state_changed.emit()
	return true


func apply_channels(heights: Dictionary, materials: Dictionary) -> void:
	var terrain := package.terrain
	for layer: int in materials:
		for index: int in materials[layer]:
			terrain.set_material(layer, index, materials[layer][index])
	apply(heights)
	for layer: int in materials:
		refresh_materials(layer, materials[layer])


func apply(values: Dictionary, commit := true) -> void:
	if values.is_empty():
		return
	var dimensions := package.terrain.dimensions
	var low := dimensions
	var high := Vector2i.ZERO
	for index: int in values:
		var point := Vector2i(index % dimensions.x, index / dimensions.x)
		low = low.min(point)
		high = high.max(point)
		if commit:
			set_height(index, values[index])
		else:
			package.terrain.heights[index] = values[index]
	terrain_changed.emit(Rect2i(low, high - low + Vector2i.ONE))


func set_height(index: int, value: float) -> void:
	package.terrain.heights[index] = value
	var stored := package.terrain.heights[index]
	if stored == base_heights[index]:
		edits.erase(index)
	else:
		edits[index] = stored


func fail(message: String) -> bool:
	error = message
	return false
