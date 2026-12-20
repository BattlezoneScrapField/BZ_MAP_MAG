extends SceneTree
## Wave 4 Acceptance Suite: Universal Object Browser & Native Class-Specific New-Class Placement.
##
## Full 14-step vertical slice:
##   1. Clean Stock 1192 map with ZERO pools/rocks/powerplants/scrap in-map
##   2. Object Browser scoped strictly to Stock (zero VSR/VRV leakage)
##   3. VERIFIED_NEW_CLASS vs TEMPLATE_CLONE_ONLY vs PREVIEW_ONLY_UNSUPPORTED gating
##   4. Place brand-new Stock classes (uepool01, morock03, ibpgen, npscrx) onto terrain
##   5. Move / Rotate / Label newly placed objects
##   6. Undo removes & Redo restores cleanly
##   7. BZMAG Save & Reopen round-trip
##   8. Export Native & Reimport byte/field verification
##   9. Optional export staging for real BZCC 2.0.185 Playtest confirmation

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const ObjectOrientation := preload("res://core/object_orientation.gd")
const ObjectBrowser := preload("res://tools/object_browser.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const AssetIndex := preload("res://core/asset_index.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, desc: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + desc)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("Pass plgr_bzn game_dir scratch_dir [optional_vrv_dir]")
		quit(2)
		return
	var plgr_bzn := args[0]
	var game_dir := args[1]
	var scratch := args[2]
	var vrv_dir := args[3] if args.size() >= 4 else ""

	# Step 1: Create a clean Stock 1192 Strategy map with NO uepool01, morock03, ibpgen, or npscrx
	var base_dir := scratch.path_join("stock-base")
	var writer := Snapshots.new()
	check(writer.create_native_flat_map(plgr_bzn, base_dir, 1024, 100.0, "", {
		"mod_profile": "stock",
		"mission_profile": "strategy",
		"configure_mission": true,
		"sanitize_stock_objects": true,
	}), "stage clean Stock 1192 map: " + writer.error)
	var base_bzn := base_dir.path_join(plgr_bzn.get_file())

	var editor := EditorScene.instantiate()
	root.add_child(editor)
	editor.settings_path = scratch.path_join("obj-auth-editor.cfg")
	editor.game_path.text = game_dir
	editor.vrv_path.text = vrv_dir
	editor.mod_registry.discover_installed(game_dir, vrv_dir)
	check(editor.open_map(base_bzn), "open clean Stock 1192 map in editor")
	editor.document.mod_profile = "stock"
	editor.document.mission_profile = "strategy"
	editor.document.profile_explicit = true

	var initial_count: int = editor.document.object_count()
	check(initial_count == 3, "clean Stock map starts with 3 objects (ivscout + 2x pspwn_1), got %d" % initial_count)
	for v in initial_count:
		var odf_low: String = editor.document.object_odf(v).to_lower()
		check(not (odf_low in ["uepool01", "morock03", "ibpgen", "npscrx"]),
			"clean Stock map initially has NO %s (proving genuine new-class synthesis)" % odf_low)

	# Step 2: Open Universal Object Browser and verify Stock isolation & capability badges
	editor.open_object_browser()
	var browser: ObjectBrowser = editor.object_browser
	var by_stem := {}
	for entry: Dictionary in browser.catalog_entries:
		by_stem[String(entry["stem"])] = entry
	check(by_stem.has("uepool01") and String(by_stem["uepool01"]["capability"]) == ObjectBrowser.CAP_NEW_CLASS,
		"Object Browser exposes uepool01 (Biometal Pool) as VERIFIED_NEW_CLASS")
	check(by_stem.has("morock03") and String(by_stem["morock03"]["capability"]) == ObjectBrowser.CAP_NEW_CLASS,
		"Object Browser exposes morock03 (Big Rock) as VERIFIED_NEW_CLASS")
	check(by_stem.has("ibpgen") and String(by_stem["ibpgen"]["capability"]) == ObjectBrowser.CAP_NEW_CLASS,
		"Object Browser exposes ibpgen (ISDF Power Generator) as VERIFIED_NEW_CLASS")
	check(by_stem.has("npscrx") and String(by_stem["npscrx"]["capability"]) == ObjectBrowser.CAP_NEW_CLASS,
		"Object Browser exposes npscrx (Loose Scrap) as VERIFIED_NEW_CLASS")
	# NS18 Wave H (T-254): the five wingman stems graduated from template-clone /
	# preview-only to verified 1192 writers (T-248 byte-identical reconstruction).
	# Night Hunt Stage 3 label repair: byte-identical reconstruction is NOT an
	# engine-load witness (engineLoad/gameplayBehavior stay NOT_RUN for wingman),
	# so these rows carry BINARY_VERIFIED_NEW_CLASS ([BIN]), never the
	# engine-witnessed VERIFIED_NEW_CLASS ([NEW]) tag reserved for the 13.
	check(by_stem.has("ivscout") and String(by_stem["ivscout"]["capability"]) == ObjectBrowser.CAP_BINARY_NEW_CLASS
		and String(by_stem["ivscout"]["engineLoad"]) == "NOT_RUN",
		"Object Browser exposes ivscout as BINARY_VERIFIED_NEW_CLASS, never engine-witnessed (T-248 wingman writer, 1192)")
	check(by_stem.has("ivtank") and String(by_stem["ivtank"]["capability"]) == ObjectBrowser.CAP_BINARY_NEW_CLASS
		and String(by_stem["ivtank"]["engineLoad"]) == "NOT_RUN",
		"Object Browser exposes ivtank as BINARY_VERIFIED_NEW_CLASS, never engine-witnessed (T-248 wingman writer, 1192)")
	check(not by_stem.has("ivtank_vsr") and not by_stem.has("vrv_sndpoint"),
		"Stock Object Browser strictly excludes VSR/VRV ODFs even when installed")

	# Search filter verification
	browser.search_box.text = "biometal"
	browser.rebuild_list()
	check(browser.filtered_entries.size() >= 1 and String(browser.filtered_entries[0]["stem"]) == "uepool01",
		"Object Browser search finds uepool01 by display name 'Biometal'")
	browser.search_box.text = ""
	browser.rebuild_list()

	# SAIHANDOFF-2 R16: verified human names lead; the raw ODF identity always stays
	# visible; a stem without a unitName is shown as an honest ODF-only fallback.
	var ue_entry := {}
	for entry: Dictionary in browser.catalog_entries:
		if String(entry.get("stem", "")) == "uepool01":
			ue_entry = entry
			break
	check(not ue_entry.is_empty(), "R16: uepool01 exists in the Stock catalog")
	if not ue_entry.is_empty():
		var human: String = ObjectBrowser.display_name_for(ue_entry)
		check(not human.is_empty() and human.to_lower().contains("biometal"),
			"R16: the ODF unitName provides the human name (got '%s')" % human)
		var display_row: String = ObjectBrowser.row_text(ue_entry, {human: 2}, "[NEW]")
		check(display_row.find(human) < display_row.find(String(ue_entry["odf"])) and display_row.contains(String(ue_entry["odf"])),
			"R16: the human name leads and the exact ODF stays visible (got '%s')" % display_row)
		check(display_row.contains(String(ue_entry["sourceMod"])),
			"R16: a shared human name is disambiguated by the source mod")
	var code_only := {"stem": "zzcodenly", "odf": "zzcodenly", "displayName": "zzcodenly", "category": "Craft", "sourceMod": "stock"}
	check(ObjectBrowser.display_name_for(code_only).is_empty(), "R16: a bare stem is never presented as a human name")
	check(ObjectBrowser.row_text(code_only, {}, "[VIEW]").contains("no unitName"),
		"R16: the ODF-only fallback says so instead of inventing a name")
	# Verify ODF unitName + official bz2r_loc/*.inf lazy resolution gives ivtank its verified in-game name
	var ivtank_human: String = browser.human_name_for_odf("ivtank")
	check(not ivtank_human.is_empty() and ivtank_human.to_lower() != "ivtank" and (ivtank_human.to_lower().contains("tank") or ivtank_human.to_lower().contains("sabre")),
		"R16: ODF unitName / bz2r_loc/*.inf resolves verified in-game name for ivtank (got '%s')" % ivtank_human)
	var loc_map: Dictionary = AssetIndex.index_loc_inf_names(game_dir)
	check(String(loc_map.get("ivtank", "")).to_lower().contains("sabre"),
		"R16: bz2r_loc/*.inf index reads official BZCC title for ivtank (got '%s')" % str(loc_map.get("ivtank", "")))

	# SAIHANDOFF-45 R11: a single click on a placeable row arms placement itself. The
	# old flow needed a double click or the Place button and left the Terrain Brush
	# owning the next viewport click.
	var placeable_row := -1
	for row_index in browser.item_list.item_count:
		var row_meta := int(browser.item_list.get_item_metadata(row_index))
		if row_meta >= 0 and row_meta < browser.filtered_entries.size() and String(browser.filtered_entries[row_meta]["placement"]) == ObjectBrowser.PLACE_ENABLED:
			placeable_row = row_index
			break
	check(placeable_row >= 0, "R11: catalog exposes a placeable row inside the first page")
	if placeable_row >= 0:
		var row_odf := String(browser.filtered_entries[int(browser.item_list.get_item_metadata(placeable_row))]["odf"])
		browser.place_on_select = true
		browser.item_list.select(placeable_row)
		browser.item_list.item_selected.emit(placeable_row)
		await process_frame
		check(not editor.pending_place_spec.is_empty() and String(editor.pending_place_spec.get("odf", "")) == row_odf,
			"R11: one catalog click arms OBJECT_PLACE for %s" % row_odf)
		check(editor.workspace_state.active_tool == editor.workspace_state.Tool.OBJECT_PLACE,
			"R11: one catalog click switches the tool out of the terrain brush")
		editor.cancel_place_object(false)
		browser.place_on_select = false
		browser.item_list.select(placeable_row)
		browser.item_list.item_selected.emit(placeable_row)
		await process_frame
		check(editor.pending_place_spec.is_empty(),
			"R11: with Place on select off a catalog click only inspects the entry")
		browser.place_on_select = true

	# SAIHANDOFF-2 R15: a bounded page model replaces the appended Show More list.
	check(not ("show_more_button" in browser), "R15: the Object Browser has no Show More button")
	browser.page_size = 50
	browser.page_index = 0
	browser.selected_key = ""
	browser.rebuild_list()
	var total_filtered := browser.filtered_entries.size()
	var expected_pages := maxi(1, int(ceil(float(total_filtered) / 50.0)))
	check(browser.item_list.item_count == mini(50, total_filtered),
		"R15: page 1 builds a bounded page (%d rows for %d matches)" % [browser.item_list.item_count, total_filtered])
	check(browser.page_count() == expected_pages, "R15: page count matches the filtered catalog")
	check(browser.count_label.text.contains("Page 1 /") and browser.count_label.text.contains("filtered"),
		"R15: the count label reports page position and filtered/total counts")
	check(browser.prev_button.disabled and browser.first_button.disabled,
		"R15: previous/first are disabled on the first page")
	if total_filtered > 50:
		browser.place_on_select = false
		browser.item_list.select(0)
		browser.item_list.item_selected.emit(0)
		await process_frame
		var selected_before := String(browser.selected_entry().get("odf", ""))
		var key_before: String = browser.selected_key
		browser._go_page(1)
		check(browser.page_index == 1 and browser.item_list.item_count <= 50,
			"R15: Next builds a bounded second page")
		check(browser.selected_key == key_before, "R15: the selected asset key survives the page change")
		check(not browser.selected_entry().is_empty() and String(browser.selected_entry().get("odf", "")) == selected_before,
			"R15: the selected asset resolves even while its row is off-page")
		browser._go_page(0)
		var restored := browser.item_list.get_selected_items()
		check(not restored.is_empty()
			and String(browser.filtered_entries[int(browser.item_list.get_item_metadata(restored[0]))].get("odf", "")) == selected_before,
			"R15: returning to page 1 restores the exact selected asset")
		browser._go_page(browser.page_count() - 1)
		check(browser.item_list.item_count == total_filtered - (expected_pages - 1) * 50,
			"R15: the last page holds the remainder")
		check(browser.next_button.disabled and browser.last_button.disabled,
			"R15: next/last are disabled on the last page")
		var key_event := InputEventKey.new()
		key_event.keycode = KEY_PAGEUP
		key_event.pressed = true
		var page_before := browser.page_index
		browser._on_list_gui_input(key_event)
		check(browser.page_index == page_before - 1, "R15: PageUp moves one page back from the list")
		browser.place_on_select = true
	browser.search_box.text = "uepool"
	browser._reset_paging_and_rebuild()
	check(browser.page_index == 0, "R15: a filter change resets to page 1")
	browser.search_box.text = ""
	browser.page_size = 50
	browser.page_index = 0
	browser.selected_key = ""
	browser.rebuild_list()
	browser.hide()

	# Step 3: Refusal on unverified new class (NEVER generic blob!). ivtank is
	# verified since T-248, so the refusal witness uses a genuinely
	# unverified stem; the wingman placement itself is witnessed in
	# compatibility_truth.gd (T-248 lifecycle).
	check(editor.document.place_native_object("zzunverified", Vector3(0.0, 100.0, 0.0), 1) < 0,
		"place_native_object refuses unverified class zzunverified without generic blob fallback")

	# Step 4: Place 4 brand-new verified Stock classes onto terrain through editor placement flow
	var placed_specs := [
		{"odf": "uepool01", "team": 0, "sample": Vector2(240.0, 240.0), "label": "pool_center_1"},
		{"odf": "morock03", "team": 0, "sample": Vector2(260.0, 240.0), "label": ""},
		{"odf": "ibpgen", "team": 1, "sample": Vector2(220.0, 260.0), "label": "isdf_power_1"},
		{"odf": "npscrx", "team": 0, "sample": Vector2(250.0, 255.0), "label": ""},
	]
	var placed_views: Array[int] = []
	for sp: Dictionary in placed_specs:
		editor.start_place_object(String(sp["odf"]), int(sp["team"]), -1, true)
		var v: int = editor.place_object_at_sample(sp["sample"])
		editor.cancel_place_object(false)
		check(v >= initial_count, "placed new-class %s at view %d" % [sp["odf"], v])
		if not String(sp["label"]).is_empty():
			check(editor.document.set_object_label(v, String(sp["label"])), "set custom label on newly placed %s" % sp["odf"])
		placed_views.append(v)

	check(editor.document.object_count() == initial_count + 4,
		"document now has %d objects (expected %d)" % [editor.document.object_count(), initial_count + 4])

	# Step 5: Move + Rotate newly placed uepool01 & morock03
	var pool_view := placed_views[0]
	var orig_pool_pos: Vector3 = editor.document.object_position(pool_view)
	check(editor.document.move_object(pool_view, orig_pool_pos + Vector3(16.0, 0.0, -12.0)), "move newly placed uepool01")
	check(editor.document.rotate_object(placed_views[1], deg_to_rad(45.0)), "rotate newly placed morock03")

	# Step 5b: native pitch/roll authoring. The BZN record carries the complete
	# 3x3 basis, so pitch and roll travel the same verified writer path as yaw.
	var rock_view := placed_views[1]
	var rock_before: Transform3D = editor.document.object_transform(rock_view)
	var rock_euler: Vector3 = rock_before.basis.get_euler()
	check(editor.document.set_object_rotation(rock_view, rad_to_deg(rock_euler.x) + 20.0,
		rad_to_deg(rock_euler.y) + 15.0, rad_to_deg(rock_euler.z) - 10.0),
		"author native pitch/yaw/roll on morock03: " + editor.document.error)
	var rock_authored: Transform3D = editor.document.object_transform(rock_view)
	check(not rock_authored.basis.is_equal_approx(rock_before.basis),
		"pitch/roll authoring changes the native 3x3 basis")
	check(absf(rock_authored.basis.determinant() - 1.0) < 0.001,
		"the authored basis stays a unit rotation (det %.6f)" % rock_authored.basis.determinant())
	var axes_ok := true
	for axis_vec in [rock_authored.basis.x, rock_authored.basis.y, rock_authored.basis.z]:
		if absf((axis_vec as Vector3).length() - 1.0) > 0.001:
			axes_ok = false
	check(axes_ok, "the authored basis axes are unit length")
	editor.document.undo()
	check(editor.document.object_transform(rock_view).basis.is_equal_approx(rock_before.basis),
		"Undo restores the pre-pitch/roll basis")
	editor.document.redo()
	check(editor.document.object_transform(rock_view).basis.is_equal_approx(rock_authored.basis),
		"Redo restores the authored pitch/roll basis")
	editor.object_attributes.refresh(editor.document, rock_view)
	check(editor.object_attributes.pitch_deg.visible and editor.object_attributes.roll_deg.visible,
		"the docked Attributes panel exposes Pitch and Roll controls")
	check(editor.object_attributes.pitch_deg.editable and editor.object_attributes.roll_deg.editable,
		"Pitch and Roll are editable for a single selected object")
	var rock_final: Transform3D = editor.document.object_transform(rock_view)

	# Step 5c (Wave A): orientation authoring must preserve the native scale
	# columns and refuse forms that cannot be edited without rewriting a
	# read-only property. Disposable synthetic bases on a placed object.
	var scale_view := placed_views[3]
	var scale_origin: Transform3D = editor.document.object_transform(scale_view)
	var uniform := Transform3D(Basis.from_scale(Vector3(2.0, 2.0, 2.0)), scale_origin.origin)
	editor.document.set_object_transform(scale_view, uniform)
	var uniform_undo: int = editor.document.undo_stack.size()
	check(editor.document.set_object_rotation(scale_view, 10.0, 25.0, -5.0), "a uniform non-unit scale basis accepts orientation: " + editor.document.error)
	var uniform_after: Transform3D = editor.document.object_transform(scale_view)
	var uniform_sc := uniform_after.basis.get_scale()
	check(is_equal_approx(uniform_sc.x, 2.0) and is_equal_approx(uniform_sc.y, 2.0) and is_equal_approx(uniform_sc.z, 2.0),
		"uniform non-unit scale survives orientation (%.3f, %.3f, %.3f)" % [uniform_sc.x, uniform_sc.y, uniform_sc.z])
	check(editor.document.undo_stack.size() == uniform_undo + 1, "orientation commit is one undo step")
	editor.document.undo()
	check(editor.document.object_transform(scale_view) == uniform, "undo restores the exact scaled basis")
	var nonuniform := Transform3D(Basis.from_scale(Vector3(2.0, 3.0, 4.0)), scale_origin.origin)
	editor.document.set_object_transform(scale_view, nonuniform)
	check(editor.document.set_object_rotation(scale_view, 0.0, 40.0, 0.0), "a nonuniform scale basis accepts absolute orientation: " + editor.document.error)
	var nonuniform_after: Transform3D = editor.document.object_transform(scale_view)
	var nonuniform_sc := nonuniform_after.basis.get_scale()
	check(is_equal_approx(nonuniform_sc.x, 2.0) and is_equal_approx(nonuniform_sc.y, 3.0) and is_equal_approx(nonuniform_sc.z, 4.0),
		"nonuniform scale survives absolute orientation (%.3f, %.3f, %.3f)" % [nonuniform_sc.x, nonuniform_sc.y, nonuniform_sc.z])
	var local_before: Transform3D = editor.document.object_transform(scale_view)
	check(editor.document.rotate_object_local(scale_view, Vector3.UP, deg_to_rad(30.0)), "a nonuniform scale basis accepts local yaw: " + editor.document.error)
	var local_after: Transform3D = editor.document.object_transform(scale_view)
	var local_sc := local_after.basis.get_scale()
	check(is_equal_approx(local_sc.x, 2.0) and is_equal_approx(local_sc.y, 3.0) and is_equal_approx(local_sc.z, 4.0),
		"local rotation keeps the nonuniform scale columns")
	check(not local_after.basis.is_equal_approx(local_before.basis), "local rotation changes the orientation")
	editor.document.undo()
	check(editor.document.object_transform(scale_view).basis.is_equal_approx(nonuniform_after.basis),
		"undo restores the nonuniform basis after local rotation")

	# The docked panel must read the decomposed rotation, not the raw euler of a
	# scaled matrix, and Apply must use the same authoritative values. A pure-yaw
	# matrix happens to decompose identically; a mixed rotation does not (the raw
	# euler of an R*S basis is not an orientation).
	var mixed_pose := ObjectOrientation.compose_absolute(nonuniform_after.basis, 20.0, 35.0, 10.0)
	check(bool(mixed_pose.get("ok", false)), "a mixed rotation composes onto the scaled basis: " + String(mixed_pose.get("error", "")))
	var mixed_basis: Basis = mixed_pose["basis"]
	editor.document.set_object_transform(scale_view, Transform3D(mixed_basis, scale_origin.origin))
	editor.object_attributes.refresh(editor.document, scale_view)
	check(absf(editor.object_attributes.pitch_deg.value - 20.0) < 0.2,
		"the panel displays the true pitch of a mixed scaled basis (%.3f)" % editor.object_attributes.pitch_deg.value)
	check(absf(editor.object_attributes.yaw_deg.value - 35.0) < 0.2,
		"the panel displays the true yaw of a mixed scaled basis (%.3f)" % editor.object_attributes.yaw_deg.value)
	check(absf(editor.object_attributes.roll_deg.value - 10.0) < 0.2,
		"the panel displays the true roll of a mixed scaled basis (%.3f)" % editor.object_attributes.roll_deg.value)
	var scaled_refresh: Transform3D = editor.document.object_transform(scale_view)
	var scaled_refresh_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.refresh(editor.document, scale_view)
	check(editor.document.object_transform(scale_view) == scaled_refresh and editor.document.undo_stack.size() == scaled_refresh_undo,
		"a panel refresh without edits does not rewrite the scaled basis")
	var scaled_panel_target := Vector3(editor.object_attributes.pos_x.value + 3.0,
		editor.object_attributes.pos_y.value, editor.object_attributes.pos_z.value)
	editor.object_attributes.pos_x.set_value_no_signal(scaled_panel_target.x)
	var scaled_apply_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.apply_transform()
	var scaled_position_only: Transform3D = editor.document.object_transform(scale_view)
	check(scaled_position_only.origin.distance_to(Vector3(editor.object_attributes.pos_x.value,
		editor.object_attributes.pos_y.value, editor.object_attributes.pos_z.value)) <= 0.001,
		"position-only Apply on a scaled basis reaches the target")
	check(scaled_position_only.basis == scaled_refresh.basis,
		"position-only Apply preserves all nine scaled basis components")
	check(editor.document.undo_stack.size() == scaled_apply_undo + 1, "position-only Apply is one undo step")
	var scaled_repeat_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.apply_transform()
	check(editor.document.undo_stack.size() == scaled_repeat_undo and editor.object_attributes.status_label.text.contains("unchanged"),
		"a repeated Apply with no edits is a no-op")
	editor.object_attributes.refresh(editor.document, scale_view)
	var scaled_pitch: float = editor.object_attributes.pitch_deg.value + 10.0
	editor.object_attributes.pitch_deg.set_value_no_signal(scaled_pitch)
	editor.object_attributes.apply_transform()
	var scaled_pitch_after: Transform3D = editor.document.object_transform(scale_view)
	var scaled_pitch_scale := scaled_pitch_after.basis.get_scale()
	check(is_equal_approx(scaled_pitch_scale.x, 2.0) and is_equal_approx(scaled_pitch_scale.y, 3.0) and is_equal_approx(scaled_pitch_scale.z, 4.0),
		"a panel pitch-only change preserves the nonuniform scale")
	check(absf(rad_to_deg(ObjectOrientation.editable_euler(scaled_pitch_after.basis).x) - scaled_pitch) < 0.2,
		"a panel pitch-only change reaches the requested angle")
	editor.document.undo()
	check(editor.document.object_transform(scale_view).basis.is_equal_approx(mixed_basis),
		"undo restores the mixed scaled basis after the panel pitch change")
	editor.document.undo()
	check(editor.document.object_transform(scale_view) == scaled_refresh, "undo restores the pre-Apply position and basis")
	editor.document.redo()
	check(editor.document.object_transform(scale_view) == scaled_position_only, "redo restores the position-only Apply")
	editor.document.undo()

	var extreme := Transform3D(Basis.from_scale(Vector3(1e6, 2e6, 3e6)).rotated(Vector3.UP, deg_to_rad(25.0)), scale_origin.origin)
	editor.document.set_object_transform(scale_view, extreme)
	editor.object_attributes.refresh(editor.document, scale_view)
	check(is_finite(editor.object_attributes.yaw_deg.value) and is_finite(editor.object_attributes.pitch_deg.value) \
		and is_finite(editor.object_attributes.roll_deg.value) and editor.object_attributes.pitch_deg.editable,
		"an extreme finite scaled basis still displays a finite editable orientation")
	check(absf(editor.object_attributes.yaw_deg.value - 25.0) < 0.2,
		"the extreme scaled basis reads its true yaw")
	editor.document.set_object_transform(scale_view, scale_origin)

	var refused_forms := {
		"mirrored": Basis.from_scale(Vector3(-2.0, 2.0, 2.0)),
		"sheared": Basis(Vector3(2.0, 0.0, 0.0), Vector3(0.8, 3.0, 0.0), Vector3(0.0, 0.0, 4.0)),
		"nearly singular": Basis.from_scale(Vector3(0.000001, 2.0, 2.0)),
	}
	for form_name: String in refused_forms:
		editor.document.set_object_transform(scale_view, Transform3D(refused_forms[form_name], scale_origin.origin))
		var refusal_undo: int = editor.document.undo_stack.size()
		check(not editor.document.set_object_rotation(scale_view, 10.0, 20.0, 30.0),
			"a %s basis refuses orientation" % form_name)
		check(String(editor.document.error).contains(form_name),
			"the %s refusal is explicit: %s" % [form_name, editor.document.error])
		check(editor.document.object_transform(scale_view).basis == refused_forms[form_name],
			"the %s refusal leaves the basis untouched" % form_name)
		check(editor.document.undo_stack.size() == refusal_undo,
			"the %s refusal creates no history" % form_name)
	editor.document.set_object_transform(scale_view, scale_origin)

	# Numerical safety: finite components can overflow the derived column length,
	# so decomposition validates its own derived scale, determinant and normalized
	# rotation before treating a basis as an editable orientation.
	var huge_axis := Vector3(1e20, 0.0, 0.0)
	check(is_finite(huge_axis.x) and not is_finite(huge_axis.length()), "the huge-axis fixture is finite but its length overflows")
	var huge_components := Basis(Vector3(1e20, 0.0, 0.0), Vector3(0.0, 1e20, 0.0), Vector3(0.0, 0.0, 1e20))
	check(huge_components.is_finite(), "the huge basis fixture itself is finite")
	var huge_parts := ObjectOrientation.decompose(huge_components)
	check(not bool(huge_parts.get("ok", false)), "an overflowing derived scale is refused")
	check(String(huge_parts.get("error", "")).contains("scale"), "the overflow refusal names the derived scale: %s" % String(huge_parts.get("error", "")))
	var huge_local := ObjectOrientation.compose_local(huge_components, huge_axis, 0.5)
	check(not bool(huge_local.get("ok", false)), "a local rotation with an overflowing axis is refused")
	editor.document.set_object_transform(scale_view, Transform3D(huge_components, scale_origin.origin))
	check(editor.document.object_transform(scale_view).basis == huge_components, "the fixture places the finite huge basis")
	var huge_undo: int = editor.document.undo_stack.size()
	check(not editor.document.set_object_rotation(scale_view, 10.0, 20.0, 30.0), "orientation editing refuses the overflowing derived scale")
	check(String(editor.document.error).contains("scale"), "the editor refusal names the derived scale: %s" % editor.document.error)
	check(editor.document.object_transform(scale_view).basis == huge_components, "the overflowing refusal leaves the basis untouched")
	check(editor.document.undo_stack.size() == huge_undo, "the overflowing refusal creates no history")
	check(not editor.document.object_orientation_problem(scale_view).is_empty(), "the panel reports the overflowing basis as unsupported")
	editor.document.set_object_transform(scale_view, scale_origin)

	# Combined Apply is one logical undo transaction; a refused orientation
	# cannot leave a moved object behind.
	editor.object_attributes.refresh(editor.document, scale_view)
	var pending_before: Transform3D = editor.document.object_transform(scale_view)
	editor.object_attributes.pos_x.set_value_no_signal(pending_before.origin.x + 6.0)
	editor.object_attributes.pos_z.set_value_no_signal(pending_before.origin.z - 4.0)
	editor.object_attributes.pitch_deg.set_value_no_signal(12.0)
	editor.object_attributes.yaw_deg.set_value_no_signal(40.0)
	editor.object_attributes.roll_deg.set_value_no_signal(-8.0)
	var apply_target := Vector3(editor.object_attributes.pos_x.value, editor.object_attributes.pos_y.value, editor.object_attributes.pos_z.value)
	var apply_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.apply_transform()
	var apply_after: Transform3D = editor.document.object_transform(scale_view)
	check(apply_after.origin.distance_to(apply_target) <= 0.001, "Apply commits position and orientation together")
	check(editor.document.undo_stack.size() == apply_undo + 1, "combined position and orientation Apply is one undo step")
	editor.document.undo()
	check(editor.document.object_transform(scale_view) == pending_before, "one undo reverts the combined Apply")
	editor.document.redo()
	check(editor.document.object_transform(scale_view) == apply_after, "redo restores the combined Apply")
	editor.object_attributes.pos_x.set_value_no_signal(apply_after.origin.x + 99.0)
	editor.object_attributes.refresh(editor.document, scale_view)
	check(absf(editor.object_attributes.pos_x.value - apply_after.origin.x) <= 0.11,
		"refresh discards an unapplied position edit")
	var world_before: Transform3D = editor.document.object_transform(scale_view)
	var world_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.quick_rotate_selected(15.0)
	check(editor.document.object_transform(scale_view).basis.is_equal_approx(world_before.basis.rotated(Vector3.UP, deg_to_rad(15.0))),
		"the world-axis yaw control rotates around world UP")
	check(editor.document.undo_stack.size() == world_undo + 1, "world-axis yaw is one undo step")
	editor.document.undo()
	editor.document.set_object_transform(scale_view, scale_origin)

	editor.document.set_object_transform(scale_view, Transform3D(Basis.from_scale(Vector3(-2.0, 2.0, 2.0)), scale_origin.origin))
	editor.object_attributes.refresh(editor.document, scale_view)
	check(not editor.object_attributes.pitch_deg.editable and not editor.object_attributes.roll_deg.editable
		and not editor.object_attributes.yaw_deg.editable,
		"an unsupported basis disables every orientation field")
	check(editor.object_attributes.pitch_p15_btn.disabled and editor.object_attributes.roll_m15_btn.disabled,
		"an unsupported basis disables the local tilt buttons")
	check(editor.object_attributes.orientation_readonly_label.text.contains("orientation editing unavailable"),
		"the panel explains why orientation editing is unavailable")
	var refused_before: Transform3D = editor.document.object_transform(scale_view)
	var refused_panel_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.pos_x.set_value_no_signal(refused_before.origin.x + 5.0)
	editor.object_attributes.pitch_deg.set_value_no_signal(20.0)
	editor.object_attributes.apply_transform()
	check(editor.document.object_transform(scale_view) == refused_before,
		"a refused orientation Apply leaves the object unmoved")
	check(editor.document.undo_stack.size() == refused_panel_undo,
		"a refused orientation Apply creates no history")
	editor.document.set_object_transform(scale_view, scale_origin)
	var multi_views: Array[int] = [rock_view, scale_view]
	editor.object_attributes.refresh_selection(editor.document, multi_views)
	check(not editor.object_attributes.yaw_deg.editable and not editor.object_attributes.pitch_deg.editable,
		"multi-selection keeps pitch/roll/yaw read-only")
	var multi_undo: int = editor.document.undo_stack.size()
	editor.object_attributes.quick_rotate_local_selected(Vector3.RIGHT, 15.0)
	check(editor.document.undo_stack.size() == multi_undo, "Quick Tilt refuses a multi-selection")
	editor.object_attributes.refresh(editor.document, scale_view)

	# Euler edge cases: exact requested basis, gimbal proximity, 180° wrap and a
	# repeated identical request that must not create history.
	var euler_undo: int = editor.document.undo_stack.size()
	check(editor.document.set_object_rotation(scale_view, 90.0, 0.0, 0.0), "±90° pitch is accepted")
	var euler_basis: Basis = editor.document.object_transform(scale_view).basis
	check(euler_basis.is_equal_approx(Basis.from_euler(Vector3(deg_to_rad(90.0), 0.0, 0.0))),
		"±90° pitch writes the requested basis")
	check(editor.document.set_object_rotation(scale_view, 90.0, 0.0, 0.0), "an identical repeated orientation is a safe no-op")
	check(editor.document.undo_stack.size() == euler_undo + 1, "the identical repeat adds no history")
	check(editor.document.set_object_rotation(scale_view, 0.0, 180.0, 0.0), "180° yaw is accepted")
	check(editor.document.set_object_rotation(scale_view, 89.9, 45.0, 0.0), "near-gimbal pitch is accepted")
	check(editor.document.object_transform(scale_view).basis.is_finite(), "the near-gimbal basis stays finite")
	editor.document.set_object_transform(scale_view, scale_origin)

	# Step 6: Undo & Redo check on last placement
	var rock_extra_before: int = editor.document.object_count()
	var temp_view: int = editor.document.place_native_object("iblite", Vector3(32.0, 100.0, 32.0), 0)
	check(temp_view >= 0 and editor.document.object_count() == rock_extra_before + 1, "place iblite for Undo/Redo test")
	editor.document.undo()
	check(editor.document.object_count() == rock_extra_before, "Undo cleanly removes newly placed native-class iblite")
	editor.document.redo()
	check(editor.document.object_count() == rock_extra_before + 1 and editor.document.object_odf(temp_view) == "iblite",
		"Redo cleanly restores newly placed native-class iblite")

	# Step 7: Save .bzmag project and reopen cleanly
	var bzmag_path := scratch.path_join("new-class-test.bzmag")
	var saver := Snapshots.new()
	check(saver.save_project(editor.document, bzmag_path), "save .bzmag with native new-class additions: " + saver.error)
	var reopened := Document.new()
	check(reopened.open(bzmag_path), "reopen .bzmag with native new-class additions: " + reopened.error)
	check(reopened.object_count() == editor.document.object_count()
		and reopened.object_odf(pool_view) == "uepool01"
		and reopened.object_label(pool_view) == "pool_center_1"
		and reopened.object_odf(placed_views[2]) == "ibpgen"
		and reopened.object_team(placed_views[2]) == 1
		and reopened.object_odf(temp_view) == "iblite"
		and reopened.object_transform(rock_view).basis.is_equal_approx(rock_final.basis),
		"reopened .bzmag preserves all native new-class ODFs, teams, labels and transforms (including pitch/roll)")

	# Step 8: Export Native and verify full re-import (Snapshots.export_native checks EVERY field!)
	var export_dir := scratch.path_join("exported-stock-new-classes")
	var exporter := Snapshots.new()
	check(exporter.export_native(reopened, export_dir),
		"export native BZN 1192 with 5 synthesized new classes: " + exporter.error)
	var exp_bzn := export_dir.path_join(plgr_bzn.get_file())
	var verify_pkg := Package.new()
	check(verify_pkg.open(exp_bzn), "reimport exported Stock 1192 BZN with new classes: " + verify_pkg.error)
	check(verify_pkg.objects.size() == initial_count + 5,
		"reimported native BZN contains all %d objects (got %d)" % [initial_count + 5, verify_pkg.objects.size()])
	var found_odfs := {}
	for obj: Dictionary in verify_pkg.objects:
		found_odfs[String(obj["odf"]).to_lower()] = obj
	check(found_odfs.has("uepool01") and String(found_odfs["uepool01"]["label"]) == "pool_center_1",
		"reimported BZN has synthesized uepool01 with custom label")
	check(found_odfs.has("morock03") and found_odfs.has("npscrx") and found_odfs.has("iblite"),
		"reimported BZN has synthesized morock03, npscrx and iblite")
	check(found_odfs.has("ibpgen") and int(found_odfs["ibpgen"]["team"]) == 1 and String(found_odfs["ibpgen"]["label"]) == "isdf_power_1",
		"reimported BZN has synthesized ibpgen on team 1 with custom label")
	check(found_odfs.has("morock03") and (found_odfs["morock03"]["transform"] as Transform3D).basis.is_equal_approx(rock_final.basis),
		"reimported BZN preserves the authored pitch/yaw/roll basis")
	# Independent byte-level witness: the twelve authored float32 words in the
	# native record (nine basis components plus three origin components) equal
	# the authored transform, and every unaffected record keeps its exact bytes.
	var exp_bytes := FileAccess.get_file_as_bytes(exp_bzn)
	var matrix_at := int(found_odfs["morock03"]["matrix_offset"])
	var origin_at := int(found_odfs["morock03"]["position_offset"])
	var witness_ok := true
	for axis in 3:
		var vec: Vector3 = rock_final.basis.x if axis == 0 else (rock_final.basis.y if axis == 1 else rock_final.basis.z)
		for comp in 3:
			var expected32 := PackedFloat32Array([vec[comp]])[0]
			if exp_bytes.decode_float(matrix_at + axis * 16 + comp * 4) != expected32:
				witness_ok = false
	for comp in 3:
		var expected_origin32 := PackedFloat32Array([rock_final.origin[comp]])[0]
		if exp_bytes.decode_float(origin_at + comp * 4) != expected_origin32:
			witness_ok = false
	check(witness_ok, "the exported native record carries the exact twelve authored floats (nine basis + three origin)")
	var base_pkg := Package.new()
	check(base_pkg.open(base_bzn), "reopen the source package for the unaffected-byte witness: " + base_pkg.error)
	var base_bytes := FileAccess.get_file_as_bytes(base_bzn)
	var unaffected_bytes_ok := true
	for i in mini(base_pkg.objects.size(), verify_pkg.objects.size()):
		var base_entry: Dictionary = base_pkg.objects[i]
		var export_entry: Dictionary = verify_pkg.objects[i]
		if base_bytes.slice(int(base_entry["start"]), int(base_entry["end"])) != exp_bytes.slice(int(export_entry["start"]), int(export_entry["end"])):
			unaffected_bytes_ok = false
	check(unaffected_bytes_ok, "every unaffected object record is byte-identical in the native export")
	var unaffected_ok := true
	for i in mini(editor.document.object_count(), verify_pkg.objects.size()):
		if i == rock_view:
			continue
		if not (verify_pkg.objects[i]["transform"] as Transform3D).is_equal_approx(editor.document.object_transform(i)):
			unaffected_ok = false
	check(unaffected_ok, "every unaffected object keeps its transform through the native export")

	# Step 9: Verify Mod Environment scoping switches cleanly when switching to VRV
	if editor.mod_registry.has_profile("vrv") and bool(editor.mod_registry.get_profile("vrv").get("installed", false)):
		editor.document.set_target_profile("vrv", "strategy")
		browser.refresh_catalog()
		var vrv_stems := {}
		for entry: Dictionary in browser.catalog_entries:
			vrv_stems[String(entry["stem"])] = true
		check(vrv_stems.has("ivtank_vsr") or vrv_stems.has("vrv_sndpoint"),
			"Object Browser dynamically updates to show VRV/VSR ODFs when switching environment to VRV")
		editor.document.set_target_profile("stock", "strategy")
		browser.refresh_catalog()

	# =========================================================================
	# Step 10 (WAVE 3 P0): Object Browser Missing-Asset & Capability Matrix (10 cases)
	# =========================================================================
	# 10a) Empty asset index (no game_dir): NEVER advertise VERIFIED_NEW_CLASS or enable Place!
	var empty_reg := ModRegistry.new()
	var empty_browser := ObjectBrowser.new()
	root.add_child(empty_browser)
	empty_browser.begin(editor.document, empty_reg, "", "")
	var empty_by_stem := {}
	for e: Dictionary in empty_browser.catalog_entries:
		empty_by_stem[String(e["stem"])] = e
	for req_stem in ["uepool01", "morock03", "ibpgen", "npscrx", "iblite", "pspwn_1"]:
		check(empty_by_stem.has(req_stem)
			and String(empty_by_stem[req_stem]["serialization"]) == ObjectBrowser.SER_NATIVE_WRITER
			and String(empty_by_stem[req_stem]["assetAvailability"]) == ObjectBrowser.ASSET_MISSING
			and String(empty_by_stem[req_stem]["placement"]) == ObjectBrowser.PLACE_DISABLED
			and String(empty_by_stem[req_stem]["capability"]) != ObjectBrowser.CAP_NEW_CLASS
			and String(empty_by_stem[req_stem]["capability"]) != ObjectBrowser.CAP_BINARY_NEW_CLASS,
			"W3 empty asset index refuses VERIFIED_NEW_CLASS/BINARY_VERIFIED_NEW_CLASS/placement for missing '%s'" % req_stem)
	check(empty_browser.place_mode_button.disabled and empty_browser.place_cursor_button.disabled,
		"W3 empty asset index disables Place buttons")
	empty_browser.hide()

	# 10b) Partial Stock install: uepool01 loose + morock03 packed + ibpgen missing + missing geometry mesh
	var synth_g := scratch.path_join("w3-synth-game")
	DirAccess.make_dir_recursive_absolute(synth_g.path_join("bz2r_res/objects"))
	DirAccess.make_dir_recursive_absolute(synth_g.path_join("bz2r_loc"))
	var exe_buf := PackedByteArray(); exe_buf.resize(8192)
	var ef := FileAccess.open(synth_g.path_join("battlezone2.exe"), FileAccess.WRITE); ef.store_buffer(exe_buf); ef.close()
	var pf := FileAccess.open(synth_g.path_join("bz2r_res/objects/uepool01.odf"), FileAccess.WRITE)
	pf.store_string("[GameObjectClass]\nclassLabel = \"deposit\"\ngeometryName = \"missing_pool_mesh.fbx\"\nunitName = \"Biometal Pool\"\n")
	pf.close()
	# Put morock03.odf inside a real DOCP v2 .pak!
	var rock_odf := "[GameObjectClass]\nclassLabel = \"I76Building\"\ngeometryName = \"morock03.fbx\"\nunitName = \"Packed Rock\"\n".to_ascii_buffer()
	_write_test_docp_pak(synth_g.path_join("bz2r_res/props.pak"), "morock03.odf", rock_odf)
	# Put ibpgen.odf ONLY in a separate unsupported/disabled custom mod!
	var synth_ws := scratch.path_join("w3-synth-ws")
	DirAccess.make_dir_recursive_absolute(synth_ws.path_join("800001"))
	var w1 := FileAccess.open(synth_ws.path_join("800001/800001.ini"), FileAccess.WRITE)
	w1.store_string("[WORKSHOP]\nmodName = \"Parent Mod\"\nmodType = \"config\"\nassetDependencies = \"800002\"\n"); w1.close()
	DirAccess.make_dir_recursive_absolute(synth_ws.path_join("800002"))
	var w2 := FileAccess.open(synth_ws.path_join("800002/800002.ini"), FileAccess.WRITE)
	w2.store_string("[WORKSHOP]\nmodName = \"Dep Mod\"\nmodType = \"config\"\n"); w2.close()
	var d_odf := FileAccess.open(synth_ws.path_join("800002/ibpgen.odf"), FileAccess.WRITE)
	d_odf.store_string("[GameObjectClass]\nclassLabel = \"powerplant\"\ngeometryName = \"ibpgen00.fbx\"\n"); d_odf.close()

	# Open Object Browser BEFORE mod_registry.discover_installed() ran -> auto-discovers!
	var lazy_reg := ModRegistry.new()
	var synth_browser := ObjectBrowser.new()
	root.add_child(synth_browser)
	synth_browser.begin(editor.document, lazy_reg, synth_g, "")
	var sb_map := {}
	for e: Dictionary in synth_browser.catalog_entries:
		sb_map[String(e["stem"])] = e
	check(String(sb_map["uepool01"]["assetAvailability"]) == ObjectBrowser.ASSET_AVAILABLE
		and String(sb_map["uepool01"]["placement"]) == ObjectBrowser.PLACE_ENABLED,
		"W3 loose uepool01 in synth game is AVAILABLE & ENABLED (auto-discovered before manual scan)")
	var pool_caps := synth_browser.inspect_entry_capabilities(sb_map["uepool01"])
	check(String(pool_caps["preview"]) == ObjectBrowser.PREVIEW_MISSING_MESH,
		"W3 missing geometry mesh surfaces as PREVIEW_MISSING_MESH separately from ODF availability")
	check(String(sb_map["morock03"]["assetAvailability"]) == ObjectBrowser.ASSET_AVAILABLE_PACKED
		and String(sb_map["morock03"]["placement"]) == ObjectBrowser.PLACE_ENABLED,
		"W3 packed morock03 inside DOCP .pak is AVAILABLE_PACKED & ENABLED")
	check(String(sb_map["ibpgen"]["assetAvailability"]) == ObjectBrowser.ASSET_MISSING
		and String(sb_map["ibpgen"]["placement"]) == ObjectBrowser.PLACE_DISABLED,
		"W3 ibpgen missing from Stock (present only in another mod) is MISSING & DISABLED")

	# 10c) ODF present ONLY in disabled dependency -> MISSING & DISABLED!
	lazy_reg.discover_installed(synth_g, "", synth_ws)
	editor.document.set_target_profile("custom:ws-800001", "blank")
	synth_browser.refresh_catalog()
	var mod_on_map := {}
	for e: Dictionary in synth_browser.catalog_entries:
		mod_on_map[String(e["stem"])] = e
	check(String(mod_on_map["ibpgen"]["assetAvailability"]) == ObjectBrowser.ASSET_AVAILABLE
		and String(mod_on_map["ibpgen"]["placement"]) == ObjectBrowser.PLACE_ENABLED,
		"W3 ibpgen available when dependency 800002 is enabled")
	lazy_reg.set_mod_enabled("custom:ws-800002", false)
	synth_browser.refresh_catalog()
	var mod_off_map := {}
	for e: Dictionary in synth_browser.catalog_entries:
		mod_off_map[String(e["stem"])] = e
	check(String(mod_off_map["ibpgen"]["assetAvailability"]) == ObjectBrowser.ASSET_MISSING
		and String(mod_off_map["ibpgen"]["placement"]) == ObjectBrowser.PLACE_DISABLED,
		"W3 ODF present only in disabled dependency 800002 becomes MISSING & DISABLED")

	# 10d) Asset deleted while Object Browser is open -> placement automatically refuses!
	editor.document.set_target_profile("stock", "strategy")
	synth_browser.refresh_catalog()
	var emit_count := [0]
	synth_browser.place_at_cursor_requested.connect(func(_o, _t, _v, _n): emit_count[0] += 1)
	synth_browser.search_box.text = "uepool01"
	synth_browser.rebuild_list()
	DirAccess.remove_absolute(synth_g.path_join("bz2r_res/objects/uepool01.odf"))
	synth_browser.request_place_at_cursor()
	check(emit_count[0] == 0 and synth_browser.place_cursor_button.disabled,
		"W3 deleting uepool01.odf while Object Browser is open immediately blocks placement")

	# 10e) Fast UI asset cache: validated directory-tree changes refresh the
	# catalog, explicit Refresh bypasses the cache, placement sync is cheap.
	var fast_reg := ModRegistry.new()
	fast_reg.use_fast_asset_cache = true
	fast_reg.discover_installed(synth_g, "", synth_ws)
	AssetIndex.clear_cache()
	var fast_browser := ObjectBrowser.new()
	root.add_child(fast_browser)
	editor.document.set_target_profile("stock", "strategy")
	fast_browser.begin(editor.document, fast_reg, synth_g, "")
	var starts := {}
	for e: Dictionary in fast_browser.catalog_entries:
		starts[String(e["stem"])] = e
	var fast_probe_path := synth_g.path_join("bz2r_res/objects/uepool01.odf")
	var probe_file := FileAccess.open(fast_probe_path, FileAccess.WRITE)
	probe_file.store_string("[GameObjectClass]\nclassLabel = \"deposit\"\ngeometryName = \"missing_pool_mesh.fbx\"\nunitName = \"Biometal Pool\"\n")
	probe_file.close()
	var changed: bool = fast_browser._sync_if_assets_changed()
	var refreshed := {}
	for e: Dictionary in fast_browser.catalog_entries:
		refreshed[String(e["stem"])] = e
	check(starts.has("uepool01")
		and String(starts["uepool01"]["assetAvailability"]) == ObjectBrowser.ASSET_MISSING
		and changed
		and String(refreshed["uepool01"]["assetAvailability"]) == ObjectBrowser.ASSET_AVAILABLE,
		"W3 fast asset cache detects an added ODF and refreshes the catalog")
	var revision_before: int = fast_browser.catalog_revision
	fast_browser.request_place_at_cursor()
	check(fast_browser.catalog_revision == revision_before,
		"W3 fast placement sync does not rescan unchanged asset roots")
	DirAccess.remove_absolute(fast_probe_path)
	fast_browser.refresh_catalog(true)
	var after_remove := {}
	for e: Dictionary in fast_browser.catalog_entries:
		after_remove[String(e["stem"])] = e
	check(String(after_remove["uepool01"]["assetAvailability"]) == ObjectBrowser.ASSET_MISSING,
		"W3 explicit fast Refresh sees a removed ODF")
	fast_browser.queue_free()

	empty_browser.queue_free()
	synth_browser.queue_free()

	print("EXPORTED_PLAYTEST_BZN=" + exp_bzn)
	editor.free()
	print("Wave 3 & 4 Universal Object Browser & Native New-Class Authoring checks complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _write_test_docp_pak(path: String, entry_name: String, payload: PackedByteArray) -> void:
	var full := PackedByteArray()
	full.resize(56)
	var offset := full.size()
	full.append_array(payload)
	var dir_offset := full.size()
	var nb := entry_name.to_ascii_buffer()
	var hdr := PackedByteArray(); hdr.resize(5); hdr.encode_u32(0, 0); hdr[4] = nb.size()
	full.append_array(hdr)
	full.append_array(nb)
	var tail := PackedByteArray(); tail.resize(12)
	tail.encode_u32(0, offset); tail.encode_u32(4, payload.size()); tail.encode_u32(8, payload.size())
	full.append_array(tail)
	var magic := "DOCP".to_ascii_buffer()
	for i in 4:
		full[i] = magic[i]
	full.encode_u32(4, 2); full.encode_u32(16, 1); full.encode_u32(20, dir_offset)
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_buffer(full); f.close()
