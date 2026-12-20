extends VBoxContainer
## Left-dock Procedural Layers Manager bound directly to MapDocument.layers
## and synchronized with NodeStudio. Never creates a second independent stack.

const Document := preload("res://core/map_document.gd")
const Graph := preload("res://nodes/height_graph.gd")
const SliderField := preload("res://themes/slider_field.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")
const MaskThumbnail := preload("res://ui/mask_thumbnail.gd")
const MaskClipboard := preload("res://core/mask_clipboard.gd")
const MaskPresets := preload("res://core/mask_presets.gd")

signal layer_selected(index: int)
signal edit_graph_requested(index: int)
signal preview_requested
signal bake_requested
signal layers_mutated(message: String)
signal sculpt_preview_requested
signal sculpt_bake_requested
signal color_layers_mutated(message: String)
signal mask_actions_applied(domain: String, message: String)
signal mask_grayscale_toggled(domain: String)
signal mask_rect_select_requested
signal mask_rect_clear_requested
signal mask_rect_invert_requested
signal mask_selection_status(text: String)
signal preset_prompt_done(result: Variant)
signal edit_shader_requested(uid: int)
signal shader_layers_mutated(message: String)

var document: Document
var selected_index := 0
var badge_label := Label.new()
var draft_banner := Label.new()
var layer_list := ItemList.new()
var add_btn := Button.new()
var remove_btn := Button.new()
var up_btn := Button.new()
var down_btn := Button.new()
var enabled_check := CheckBox.new()
var opacity_field := SliderField.new()
var edit_graph_btn := Button.new()
var preview_btn := Button.new()
var bake_btn := Button.new()
var sculpt_row := HFlowContainer.new()
var sculpt_add_btn := Button.new()
var sculpt_del_btn := Button.new()
var sculpt_dup_btn := Button.new()
var sculpt_solo_btn := CheckBox.new()
var sculpt_preview_btn := Button.new()
var sculpt_bake_btn := Button.new()
var sculpt_status := Label.new()
var sculpt_list := ItemList.new()
var sculpt_rename := LineEdit.new()
var sculpt_up_btn := Button.new()
var sculpt_down_btn := Button.new()
var sculpt_opacity := SliderField.new()
var sculpt_visible := CheckBox.new()
var sculpt_mask_btn := Button.new()
var sculpt_mask_enabled := CheckBox.new()
var sculpt_mask_actions := MenuButton.new()
var sculpt_mask_gray := CheckBox.new()
var sculpt_mask_thumb := TextureRect.new()
var color_section: CollapsibleSection
var color_list := ItemList.new()
var color_add_btn := Button.new()
var color_del_btn := Button.new()
var color_dup_btn := Button.new()
var color_solo_btn := CheckBox.new()
var color_up_btn := Button.new()
var color_down_btn := Button.new()
var color_visible := CheckBox.new()
var color_opacity := SliderField.new()
var color_mask_btn := Button.new()
var color_mask_enabled := CheckBox.new()
var color_mask_actions := MenuButton.new()
var color_mask_gray := CheckBox.new()
var color_mask_thumb := TextureRect.new()
var color_rename := LineEdit.new()
var color_status := Label.new()
var shader_section: CollapsibleSection
var shader_list := ItemList.new()
var shader_add_btn := Button.new()
var shader_edit_btn := Button.new()
var shader_toggle_btn := Button.new()
var shader_del_btn := Button.new()
var shader_dup_btn := Button.new()
var shader_up_btn := Button.new()
var shader_down_btn := Button.new()
var shader_name_edit := LineEdit.new()
var shader_rename_btn := Button.new()
var shader_opacity := SpinBox.new()
var export_effects_section: CollapsibleSection
var export_effects_label := Label.new()
var status_label := Label.new()
var active_grayscale_domain := ""
## Selected-mask clipboard payload. Copy is read-only; Paste validates it
## against the target layer before mutating anything.
var mask_clipboard: Dictionary = {}
var mask_presets := MaskPresets.new()
var _mask_preset_names := {"sculpt": [], "color": []}
var mask_preset_input: Callable = Callable()
var preset_row: HFlowContainer
var preset_prompt_label: Label
var preset_name_edit: LineEdit
var preset_pick: OptionButton
var preset_confirm_btn: Button
var preset_cancel_btn: Button
var _preset_prompt_kind := ""
var _preset_prompt_domain := "sculpt"
var _active_preset_domain := "sculpt"
## One visible preset prompt may own at most one pending action; a second
## preset action is refused until the first resolves.
var _preset_prompt_open := false
var _preset_action_busy := false
var _mask_thumb_cache: Dictionary = {}
var _rebuilding := false
var _preset_metadata_cache: Dictionary = {}
## Cheap library signature (file count + newest mtime) and the last probe time.
## The probe never parses JSON, so another editor's change is noticed without a
## full enumeration on every panel refresh.
var _preset_signature: Dictionary = {}
var _preset_probe_at: Dictionary = {}
var _preset_probe_interval_msec := 250
var _mask_preset_entries := {"sculpt": [], "color": []}
var _opacity_gesture_active := false
var _opacity_gesture_index := -1
var _opacity_gesture_initial := 1.0
var _opacity_preview_value := NAN
var _sculpt_opacity_gesture_active := false
var _sculpt_opacity_gesture_uid := -1
var _sculpt_opacity_initial := 1.0
var _color_opacity_gesture_active := false
var _color_opacity_gesture_uid := -1


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	badge_label.text = "Non-Destructive Procedural Stack (Bakes to Native TER)"
	badge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(badge_label)

	draft_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	draft_banner.visible = false
	add_child(draft_banner)

	var op_row := HFlowContainer.new()
	op_row.add_theme_constant_override("h_separation", 3)
	op_row.add_theme_constant_override("v_separation", 3)
	add_child(op_row)
	for spec in [
		[add_btn, "+ Add", _on_add],
		[remove_btn, "− Del", _on_remove],
		[up_btn, "▲ Up", func(): _on_move(-1)],
		[down_btn, "▼ Dn", func(): _on_move(1)],
	]:
		var btn: Button = spec[0]
		btn.text = spec[1]
		btn.pressed.connect(spec[2])
		op_row.add_child(btn)

	layer_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layer_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layer_list.custom_minimum_size.y = 120
	layer_list.item_selected.connect(_on_select)
	layer_list.item_activated.connect(func(idx: int): edit_graph_requested.emit(idx))
	add_child(layer_list)

	var sculpt_header := Label.new()
	sculpt_header.text = "Sculpt Layers (non-destructive)"
	sculpt_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(sculpt_header)
	sculpt_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sculpt_list.custom_minimum_size.y = 64
	sculpt_list.item_selected.connect(_on_sculpt_selected)
	sculpt_list.item_activated.connect(_on_sculpt_activated)
	add_child(sculpt_list)
	sculpt_rename.placeholder_text = "Double-click layer to rename"
	sculpt_rename.editable = false
	sculpt_rename.text_submitted.connect(_on_sculpt_rename_submitted)
	sculpt_rename.focus_exited.connect(_on_sculpt_rename_focus_exit)
	add_child(sculpt_rename)
	var sculpt_move_row := HFlowContainer.new()
	sculpt_move_row.add_theme_constant_override("h_separation", 4)
	sculpt_up_btn.text = "▲ Sculpt Up"
	sculpt_up_btn.pressed.connect(func(): _on_sculpt_move(-1))
	sculpt_move_row.add_child(sculpt_up_btn)
	sculpt_down_btn.text = "▼ Sculpt Dn"
	sculpt_down_btn.pressed.connect(func(): _on_sculpt_move(1))
	sculpt_move_row.add_child(sculpt_down_btn)
	add_child(sculpt_move_row)
	var sculpt_op_row := HFlowContainer.new()
	sculpt_op_row.add_theme_constant_override("h_separation", 4)
	sculpt_op_row.add_theme_constant_override("v_separation", 3)
	add_child(sculpt_op_row)
	sculpt_visible.text = "Visible"
	sculpt_visible.toggled.connect(_on_sculpt_visible_toggled)
	sculpt_op_row.add_child(sculpt_visible)
	var sculpt_op_lbl := Label.new()
	sculpt_op_lbl.text = "Opacity"
	sculpt_op_lbl.custom_minimum_size.x = 44
	sculpt_op_row.add_child(sculpt_op_lbl)
	sculpt_opacity.min_value = 0.0
	sculpt_opacity.max_value = 1.0
	sculpt_opacity.step = 0.05
	sculpt_opacity.set_readout_width(40.0)
	sculpt_opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sculpt_opacity.bind_direct_edit(
		_on_sculpt_opacity_gesture_started,
		_on_sculpt_opacity_preview_changed,
		_on_sculpt_opacity_committed,
		_on_sculpt_opacity_cancelled
	)
	sculpt_opacity.gesture_ended.connect(_on_sculpt_opacity_gesture_ended)
	sculpt_op_row.add_child(sculpt_opacity)
	var sculpt_mask_row := HFlowContainer.new()
	sculpt_mask_row.add_theme_constant_override("h_separation", 4)
	sculpt_mask_row.add_theme_constant_override("v_separation", 3)
	_setup_mask_thumbnail(sculpt_mask_thumb, "sculpt")
	sculpt_mask_thumb.visible = false
	sculpt_mask_row.add_child(sculpt_mask_thumb)
	sculpt_mask_btn.text = "+ Mask"
	sculpt_mask_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sculpt_mask_btn.pressed.connect(_on_sculpt_mask_toggled)
	sculpt_mask_row.add_child(sculpt_mask_btn)
	sculpt_mask_enabled.text = "Mask On"
	sculpt_mask_enabled.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sculpt_mask_enabled.toggled.connect(_on_sculpt_mask_enabled_toggled)
	sculpt_mask_row.add_child(sculpt_mask_enabled)
	_make_mask_actions(sculpt_mask_actions, "sculpt")
	sculpt_mask_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sculpt_mask_row.add_child(sculpt_mask_actions)
	sculpt_mask_gray.text = "Gray View"
	sculpt_mask_gray.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sculpt_mask_gray.tooltip_text = "Show mask strength as grayscale without changing native terrain or layer data."
	sculpt_mask_gray.toggled.connect(func(on): _on_mask_gray_toggled("sculpt", on))
	sculpt_mask_row.add_child(sculpt_mask_gray)
	add_child(sculpt_mask_row)

	color_section = CollapsibleSection.new("Color Layers (non-destructive RGB)", "color-layers", true)
	add_child(color_section)
	color_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_list.custom_minimum_size.y = 56
	color_list.item_selected.connect(_on_color_selected)
	color_section.add_content(color_list)
	color_rename.placeholder_text = "Double-click layer to rename"
	color_rename.editable = false
	color_rename.text_submitted.connect(_on_color_rename_submitted)
	color_section.add_content(color_rename)
	var color_actions := HFlowContainer.new()
	color_actions.add_theme_constant_override("h_separation", 4)
	for spec in [
		[color_add_btn, "+ Color", _on_color_add],
		[color_del_btn, "− Color", _on_color_remove],
		[color_dup_btn, "⧉ Duplicate", _on_color_duplicate],
		[color_up_btn, "▲ Color", func(): _on_color_move(-1)],
		[color_down_btn, "▼ Color", func(): _on_color_move(1)],
	]:
		var btn: Button = spec[0]
		btn.text = spec[1]
		btn.pressed.connect(spec[2])
		color_actions.add_child(btn)
	color_solo_btn.text = "Solo"
	color_solo_btn.tooltip_text = "Preview only the active color layer; export still composes every enabled layer"
	color_solo_btn.toggled.connect(_on_color_solo_toggled)
	color_actions.add_child(color_solo_btn)
	color_section.add_content(color_actions)
	var color_op_row := HFlowContainer.new()
	color_op_row.add_theme_constant_override("h_separation", 4)
	color_op_row.add_theme_constant_override("v_separation", 3)
	color_visible.text = "Visible"
	color_visible.toggled.connect(_on_color_visible_toggled)
	color_op_row.add_child(color_visible)
	var color_op_lbl := Label.new()
	color_op_lbl.text = "Opacity"
	color_op_lbl.custom_minimum_size.x = 44
	color_op_row.add_child(color_op_lbl)
	color_opacity.min_value = 0.0
	color_opacity.max_value = 1.0
	color_opacity.step = 0.05
	color_opacity.set_readout_width(40.0)
	color_opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_opacity.bind_direct_edit(
		_on_color_opacity_gesture_started,
		_on_color_opacity_preview_changed,
		_on_color_opacity_committed,
		_on_color_opacity_cancelled
	)
	color_opacity.gesture_ended.connect(_on_color_opacity_gesture_ended)
	color_op_row.add_child(color_opacity)
	color_section.add_content(color_op_row)
	var color_mask_row := HFlowContainer.new()
	color_mask_row.add_theme_constant_override("h_separation", 4)
	color_mask_row.add_theme_constant_override("v_separation", 3)
	_setup_mask_thumbnail(color_mask_thumb, "color")
	color_mask_thumb.visible = false
	color_mask_row.add_child(color_mask_thumb)
	color_mask_btn.text = "+ Mask"
	color_mask_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_mask_btn.pressed.connect(_on_color_mask_toggled)
	color_mask_row.add_child(color_mask_btn)
	color_mask_enabled.text = "Mask On"
	color_mask_enabled.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_mask_enabled.toggled.connect(_on_color_mask_enabled_toggled)
	color_mask_row.add_child(color_mask_enabled)
	_make_mask_actions(color_mask_actions, "color")
	color_mask_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_mask_row.add_child(color_mask_actions)
	color_mask_gray.text = "Gray View"
	color_mask_gray.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_mask_gray.tooltip_text = "Show mask strength as grayscale without changing native terrain or layer data."
	color_mask_gray.toggled.connect(func(on): _on_mask_gray_toggled("color", on))
	color_mask_row.add_child(color_mask_gray)
	color_section.add_content(color_mask_row)
	color_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	color_section.add_content(color_status)

	enabled_check.text = "Layer Enabled"
	enabled_check.tooltip_text = "Include this procedural layer in stack evaluation and Bake."
	enabled_check.toggled.connect(_on_enabled_toggled)
	add_child(enabled_check)

	var op_val_row := HFlowContainer.new()
	op_val_row.add_theme_constant_override("h_separation", 4)
	op_val_row.add_theme_constant_override("v_separation", 3)
	add_child(op_val_row)
	var op_lbl := Label.new()
	op_lbl.text = "Opacity"
	op_lbl.custom_minimum_size.x = 54
	op_val_row.add_child(op_lbl)
	opacity_field.min_value = 0.0
	opacity_field.max_value = 1.0
	opacity_field.step = 0.05
	opacity_field.set_readout_width(40.0)
	opacity_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opacity_field.bind_direct_edit(
		_on_opacity_gesture_started,
		_on_opacity_preview_changed,
		_on_opacity_committed,
		_on_opacity_cancelled
	)
	opacity_field.gesture_ended.connect(_on_opacity_gesture_ended)
	opacity_field.value_changed.connect(_on_opacity_value_changed)
	op_val_row.add_child(opacity_field)

	var act_row := HFlowContainer.new()
	act_row.add_theme_constant_override("h_separation", 4)
	act_row.add_theme_constant_override("v_separation", 3)
	add_child(act_row)
	edit_graph_btn.text = "Edit Graph"
	edit_graph_btn.pressed.connect(func(): edit_graph_requested.emit(selected_index))
	act_row.add_child(edit_graph_btn)
	preview_btn.text = "Preview"
	preview_btn.pressed.connect(func(): preview_requested.emit())
	act_row.add_child(preview_btn)
	bake_btn.text = "Bake"
	bake_btn.pressed.connect(func(): bake_requested.emit())
	act_row.add_child(bake_btn)

	sculpt_row.add_theme_constant_override("h_separation", 4)
	add_child(sculpt_row)
	sculpt_add_btn.text = "+ Sculpt Layer"
	sculpt_add_btn.pressed.connect(func():
		if document != null:
			document.add_sculpt_layer()
			layers_mutated.emit("Added non-destructive sculpt layer.")
	)
	sculpt_row.add_child(sculpt_add_btn)
	sculpt_del_btn.text = "− Sculpt"
	sculpt_del_btn.pressed.connect(func():
		if document != null:
			document.remove_sculpt_layer(document.sculpt_index_by_uid(document.active_sculpt_uid))
			layers_mutated.emit("Removed sculpt layer.")
	)
	sculpt_row.add_child(sculpt_del_btn)
	sculpt_dup_btn.text = "⧉ Duplicate"
	sculpt_dup_btn.tooltip_text = "Duplicate the active sculpt layer (content, mask and settings; one Undo step)"
	sculpt_dup_btn.pressed.connect(_on_sculpt_duplicate)
	sculpt_row.add_child(sculpt_dup_btn)
	sculpt_solo_btn.text = "Solo"
	sculpt_solo_btn.tooltip_text = "Preview only the active sculpt layer; export and Bake still use every enabled layer"
	sculpt_solo_btn.toggled.connect(_on_sculpt_solo_toggled)
	sculpt_row.add_child(sculpt_solo_btn)
	sculpt_preview_btn.text = "Sculpt Preview"
	sculpt_preview_btn.pressed.connect(func(): sculpt_preview_requested.emit())
	sculpt_row.add_child(sculpt_preview_btn)
	sculpt_bake_btn.text = "Sculpt Bake"
	sculpt_bake_btn.pressed.connect(func(): sculpt_bake_requested.emit())
	sculpt_row.add_child(sculpt_bake_btn)
	sculpt_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(sculpt_status)

	preset_row = HFlowContainer.new()
	preset_row.add_theme_constant_override("h_separation", 4)
	preset_row.add_theme_constant_override("v_separation", 3)
	preset_row.custom_minimum_size.y = 24
	preset_prompt_label = Label.new()
	preset_prompt_label.custom_minimum_size.x = 80
	preset_prompt_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	preset_row.add_child(preset_prompt_label)
	preset_name_edit = LineEdit.new()
	preset_name_edit.placeholder_text = "Preset name"
	preset_name_edit.custom_minimum_size.x = 80
	preset_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_child(preset_name_edit)
	preset_pick = OptionButton.new()
	preset_pick.custom_minimum_size.x = 80
	preset_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_child(preset_pick)
	preset_confirm_btn = Button.new()
	preset_confirm_btn.text = "Confirm"
	preset_confirm_btn.pressed.connect(_on_preset_confirm)
	preset_row.add_child(preset_confirm_btn)
	preset_cancel_btn = Button.new()
	preset_cancel_btn.text = "Cancel"
	preset_cancel_btn.pressed.connect(_on_preset_cancel)
	preset_row.add_child(preset_cancel_btn)
	preset_row.visible = false
	add_child(preset_row)

	shader_section = CollapsibleSection.new("Shader Layers (Procedural TER Graph)", "shader-layers", true)
	add_child(shader_section)
	shader_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shader_list.custom_minimum_size.y = 56
	shader_list.item_selected.connect(func(_idx: int): _refresh_shader_and_export_report())
	shader_list.item_activated.connect(func(idx: int):
		if document != null and idx >= 0 and idx < document.shader_layers.size():
			edit_shader_requested.emit(int((document.shader_layers[idx] as Dictionary).get("uid", -1))))
	shader_section.add_content(shader_list)
	var shader_ops := HFlowContainer.new()
	shader_ops.add_theme_constant_override("h_separation", 4)
	shader_add_btn.text = "+ Shader"
	shader_add_btn.pressed.connect(_on_shader_add)
	shader_ops.add_child(shader_add_btn)
	shader_edit_btn.text = "Edit Shader"
	shader_edit_btn.pressed.connect(_on_shader_edit)
	shader_ops.add_child(shader_edit_btn)
	shader_toggle_btn.text = "Toggle"
	shader_toggle_btn.pressed.connect(_on_shader_toggle)
	shader_ops.add_child(shader_toggle_btn)
	shader_del_btn.text = "− Del"
	shader_del_btn.pressed.connect(_on_shader_del)
	shader_ops.add_child(shader_del_btn)
	shader_dup_btn.text = "⧉ Duplicate"
	shader_dup_btn.tooltip_text = "Duplicate the selected shader layer (graph, name, opacity; one Undo step)"
	shader_dup_btn.pressed.connect(_on_shader_duplicate)
	shader_ops.add_child(shader_dup_btn)
	shader_up_btn.text = "▲"
	shader_up_btn.tooltip_text = "Move the selected Shader Layer earlier in composition order"
	shader_up_btn.pressed.connect(_on_shader_move.bind(-1))
	shader_ops.add_child(shader_up_btn)
	shader_down_btn.text = "▼"
	shader_down_btn.tooltip_text = "Move the selected Shader Layer later in composition order"
	shader_down_btn.pressed.connect(_on_shader_move.bind(1))
	shader_ops.add_child(shader_down_btn)
	shader_opacity.min_value = 0
	shader_opacity.max_value = 100
	shader_opacity.step = 5
	shader_opacity.suffix = "%"
	shader_opacity.tooltip_text = "Shader Layer opacity"
	shader_opacity.value_changed.connect(_on_shader_opacity_changed)
	shader_ops.add_child(shader_opacity)
	shader_section.add_content(shader_ops)
	var shader_name_row := HFlowContainer.new()
	shader_name_row.add_theme_constant_override("h_separation", 4)
	shader_name_row.add_theme_constant_override("v_separation", 3)
	shader_name_edit.placeholder_text = "Shader layer name"
	shader_name_edit.tooltip_text = "Type a name and press Enter or click Rename"
	shader_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shader_name_edit.text_submitted.connect(func(_text: String): _on_shader_rename())
	shader_name_row.add_child(shader_name_edit)
	shader_rename_btn.text = "Rename"
	shader_rename_btn.pressed.connect(_on_shader_rename)
	shader_name_row.add_child(shader_rename_btn)
	shader_section.add_content(shader_name_row)

	export_effects_section = CollapsibleSection.new("Export Effects Report", "export-effects", true)
	add_child(export_effects_section)
	export_effects_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	export_effects_label.text = "Open a map to inspect native vs editor-only layer export effects."
	export_effects_section.add_content(export_effects_label)

	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.text = "Open a map to manage procedural layers."
	add_child(status_label)
	_install_base_tooltips()
	refresh()


func _install_base_tooltips() -> void:
	var defaults := {
		add_btn: "Add a new procedural layer (1 undo step).",
		remove_btn: "Remove the selected procedural layer (1 undo step).",
		up_btn: "Move the selected layer earlier in stack order.",
		down_btn: "Move the selected layer later in stack order.",
		opacity_field: "Opacity of the selected procedural layer.",
		edit_graph_btn: "Open the selected layer in the Node Graph workspace.",
		preview_btn: "Preview the procedural stack without baking.",
		bake_btn: "Bake the procedural stack into native terrain (1 undo step).",
		sculpt_add_btn: "Add a non-destructive sculpt layer.",
		sculpt_del_btn: "Remove the active sculpt layer (1 undo step).",
		sculpt_preview_btn: "Preview the active sculpt layer.",
		sculpt_bake_btn: "Bake the Sculpt preview into native terrain (1 undo step).",
		sculpt_up_btn: "Move the active sculpt layer earlier.",
		sculpt_down_btn: "Move the active sculpt layer later.",
		sculpt_visible: "Show or hide the active sculpt layer in preview and Bake.",
		sculpt_opacity: "Opacity of the active sculpt layer.",
		sculpt_mask_btn: "Add or remove a mask on the active sculpt layer.",
		sculpt_mask_enabled: "Use the active sculpt layer's mask.",
		sculpt_rename: "Name of the active sculpt layer.",
		color_add_btn: "Add a non-destructive color layer.",
		color_del_btn: "Remove the active color layer (1 undo step).",
		color_dup_btn: "Duplicate the active color layer (1 undo step).",
		color_up_btn: "Move the active color layer earlier.",
		color_down_btn: "Move the active color layer later.",
		color_visible: "Show or hide the active color layer in preview and export.",
		color_opacity: "Opacity of the active color layer.",
		color_mask_btn: "Add or remove a mask on the active color layer.",
		color_mask_enabled: "Use the active color layer's mask.",
		color_rename: "Name of the active color layer.",
		shader_add_btn: "Add a procedural Shader Layer.",
		shader_edit_btn: "Open the selected Shader Layer in the Shader Graph workspace.",
		shader_toggle_btn: "Enable or disable the selected Shader Layer.",
		shader_del_btn: "Remove the selected Shader Layer (1 undo step).",
		shader_rename_btn: "Rename the selected Shader Layer.",
	}
	for ctrl: Control in defaults:
		if String(ctrl.tooltip_text).strip_edges().is_empty():
			ctrl.tooltip_text = String(defaults[ctrl])


func _set_tip_state(control: Control, enabled: bool, reason: String) -> void:
	if not control.has_meta("base_tooltip"):
		control.set_meta("base_tooltip", control.tooltip_text)
	var base_tip := String(control.get_meta("base_tooltip"))
	if control is BaseButton:
		(control as BaseButton).disabled = not enabled
	elif control is SliderField:
		(control as SliderField).editable = enabled
	elif control is SpinBox:
		(control as SpinBox).editable = enabled
	elif control is LineEdit:
		(control as LineEdit).editable = enabled
	control.tooltip_text = base_tip if enabled else reason


func bind_document(doc: Document, active_index: int = 0) -> void:
	if _opacity_gesture_active:
		_opacity_gesture_active = false
		_opacity_gesture_index = -1
		_opacity_preview_value = NAN
		opacity_field.cancel_gesture()
	if _sculpt_opacity_gesture_active:
		_sculpt_opacity_gesture_active = false
		_sculpt_opacity_gesture_uid = -1
		if document != null:
			document.cancel_sculpt_opacity_preview()
		sculpt_opacity.cancel_gesture()
	if _color_opacity_gesture_active:
		_color_opacity_gesture_active = false
		_color_opacity_gesture_uid = -1
		if document != null:
			document.cancel_color_opacity_preview()
		color_opacity.cancel_gesture()
	if document != null and document.preview_owner == "mask_grayscale":
		document.exit_mask_grayscale()
	document = doc
	selected_index = active_index
	_cancel_preset_prompt()
	_mask_thumb_cache.clear()
	set_mask_grayscale_active("")
	set_draft_status(false, false, "")
	refresh()


## Compact docked preset row. All controls live in the existing Layers panel;
## no standalone Mask Editor window is created.


func _make_mask_actions(menu: MenuButton, domain: String) -> void:
	menu.text = "Mask Actions"
	menu.tooltip_text = "Fill, clear, invert, copy, paste or duplicate the selected layer's mask (one Undo step per mutation)."
	var popup := menu.get_popup()
	for spec in [["Fill White", 0], ["Fill Black", 1], ["Clear Overrides", 2], ["Invert", 3]]:
		popup.add_item(String(spec[0]), int(spec[1]))
	popup.add_separator()
	for spec in [["Copy Mask", 4], ["Paste Mask", 5], ["Duplicate Mask to New Layer", 6]]:
		popup.add_item(String(spec[0]), int(spec[1]))
	popup.add_separator()
	for spec in [["Save as Preset…", 7], ["Apply Preset", 8], ["Rename Preset…", 9], ["Delete Preset", 10]]:
		popup.add_item(String(spec[0]), int(spec[1]))
	popup.add_separator()
	for spec in [["Draw Rectangle Selection", 11], ["Clear Rectangle", 12], ["Invert Rectangle", 13]]:
		popup.add_item(String(spec[0]), int(spec[1]))
	popup.id_pressed.connect(func(id: int): _on_mask_action(domain, id))


## Utilities that edit a mask need an attached mask; Copy and Duplicate also do.
## Paste only needs a compatible clipboard and a live target layer, so Mask
## Actions stays usable on an unmasked layer instead of blocking the workflow.
func _sync_mask_action_items(menu: MenuButton, domain: String, has_mask: bool, has_layer: bool) -> void:
	var popup := menu.get_popup()
	_set_tip_state(menu, document != null and has_layer, "Select a layer to use Mask Actions.")
	var compatible := false
	if document != null and has_layer and not mask_clipboard.is_empty():
		compatible = MaskClipboard.validate(mask_clipboard, domain,
			document.package.terrain.dimensions, document.package.terrain.heights.size())
	for id in range(0, 4):
		popup.set_item_disabled(popup.get_item_index(id), not has_mask)
	popup.set_item_disabled(popup.get_item_index(4), not has_mask)
	popup.set_item_disabled(popup.get_item_index(5), not compatible)
	popup.set_item_disabled(popup.get_item_index(6), not has_mask)
	_refresh_mask_presets(domain)
	var names: Array = _mask_preset_names[domain]
	popup.set_item_disabled(popup.get_item_index(7), not has_mask)
	popup.set_item_disabled(popup.get_item_index(8), names.is_empty())
	popup.set_item_disabled(popup.get_item_index(9), names.is_empty())
	popup.set_item_disabled(popup.get_item_index(10), names.is_empty())


func _handle_mask_rect_action(action: int, domain: String = "sculpt") -> void:
	if action >= 11 and action <= 13 and document == null:
		return
	var was_disabled := not document.mask_selection_enabled
	var was_inverted := document.mask_selection_inverted
	match action:
		11:
			mask_rect_select_requested.emit()
			mask_actions_applied.emit(domain, "Mask Rect Select: drag a rectangle in either viewport.")
		12:
			if mask_rect_clear_requested.get_connections().is_empty():
				if not document.set_mask_selection(Rect2i(), false):
					_mask_status(domain).text = "[ERR] " + document.error
					return
				refresh()
				mask_actions_applied.emit(domain, "Mask rectangle cleared; brush is unconstrained.")
			else:
				mask_rect_clear_requested.emit()
		13:
			if mask_rect_invert_requested.get_connections().is_empty():
				if not document.invert_mask_selection():
					_mask_status(domain).text = "[ERR] " + document.error
					return
				refresh()
				mask_actions_applied.emit(domain, "Mask rectangle inverted.")
			else:
				mask_rect_invert_requested.emit()
	if action == 12:
		mask_selection_status.emit("Mask selection cleared; paint unrestricted.")
	elif action == 13:
		var label := "Paint inside selection"
		if not was_disabled:
			label = "Paint outside selection" if not was_inverted else "Paint inside selection"
		mask_selection_status.emit(label)


## Bounded external-change detection: a directory signature, throttled to one
## stat pass per interval. No JSON is parsed, so two editor instances can share
## one library without a per-frame enumeration.
func _preset_library_signature(domain: String) -> String:
	var directory := mask_presets.root.path_join(domain)
	var handle := DirAccess.open(directory)
	if handle == null:
		return "missing"
	var count := 0
	var newest := 0
	for file in handle.get_files():
		if not file.ends_with(".json"):
			continue
		count += 1
		newest = maxi(newest, FileAccess.get_modified_time(directory.path_join(file)))
	return "%d:%d" % [count, newest]


## Preset metadata is cached per domain and invalidated by a real library
## mutation or by an external signature change. `_rebuilding` guards panel
## signal recursion only and must never decide cache validity, because refresh()
## keeps it set for the whole rebuild.
func _refresh_mask_presets(domain: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_preset_probe_at.get(domain, -1000000)) >= _preset_probe_interval_msec:
		_preset_probe_at[domain] = now
		var signature := _preset_library_signature(domain)
		if _preset_metadata_cache.has(domain) and signature != String(_preset_signature.get(domain, "")):
			# Another editor changed the library: re-enumerate once, next probe.
			_preset_metadata_cache.erase(domain)
		_preset_signature[domain] = signature
	var entries: Array = _preset_metadata_cache.get(domain, [])
	if not _preset_metadata_cache.has(domain):
		entries = mask_presets.list(domain)
		_preset_metadata_cache[domain] = entries
		_preset_signature[domain] = _preset_library_signature(domain)
	var names: Array[String] = []
	for entry: Dictionary in entries:
		names.append(String(entry["name"]))
	_mask_preset_names[domain] = names
	_mask_preset_entries[domain] = entries


func _invalidate_preset_metadata(domain: String) -> void:
	_preset_metadata_cache.erase(domain)
	_refresh_mask_presets(domain)


## The prompt row is bound to the entries that the caller will later index.
## It never re-enumerates a library on its own: a picker entry and the item it
## resolves to must stay the same object even when the store changes later.
func _show_preset_prompt(kind: String, title: String, entries: Array = [], default_name: String = "", domain: String = "") -> void:
	_preset_prompt_kind = kind
	if not domain.is_empty():
		_preset_prompt_domain = domain
	preset_prompt_label.text = title
	preset_name_edit.visible = kind == "name"
	preset_name_edit.text = default_name
	preset_pick.visible = kind == "choice"
	if kind == "choice":
		preset_pick.clear()
		for entry: Dictionary in entries:
			var label := String(entry.get("name", ""))
			var detail := String(entry.get("description", ""))
			if not detail.is_empty():
				label += " — " + detail
			preset_pick.add_item(label)
		if preset_pick.item_count > 0:
			preset_pick.select(0)
	var verb := "Confirm"
	if kind == "replace":
		verb = "Replace"
	elif kind == "name" and title.contains("Rename"):
		verb = "Rename"
	elif kind == "name":
		verb = "Save"
	preset_confirm_btn.text = verb
	preset_row.visible = true
	_preset_prompt_open = true


## Confirm and Cancel are terminal for the visible prompt. A second press after
## it closed must not resume a waiter, emit a duplicate completion or mutate.
func _on_preset_confirm() -> void:
	if not _preset_prompt_open:
		return
	var result: Variant = true
	match _preset_prompt_kind:
		"name":
			result = preset_name_edit.text.strip_edges()
		"choice":
			result = preset_pick.selected
	_preset_prompt_open = false
	preset_row.visible = false
	_preset_prompt_kind = ""
	preset_prompt_done.emit(result)


func _on_preset_cancel() -> void:
	if not _preset_prompt_open:
		return
	_preset_prompt_open = false
	preset_row.visible = false
	_preset_prompt_kind = ""
	preset_prompt_done.emit(null)


## Used when the prompt's context disappears (document rebind, preset root
## change). The waiting action resumes with null and must abort on its own
## identity revalidation.
func _cancel_preset_prompt() -> void:
	if not _preset_prompt_open:
		return
	_preset_prompt_open = false
	_preset_prompt_kind = ""
	if preset_row != null:
		preset_row.visible = false
	preset_prompt_done.emit(null)


func _ask_mask_preset_name(title: String, label: String) -> String:
	if mask_preset_input.is_valid():
		return String(mask_preset_input.call(title, label, ""))
	_show_preset_prompt("name", "%s — %s" % [title, label])
	var result: Variant = await preset_prompt_done
	return "" if result == null else String(result)


## The domain is always supplied by the action that owns it. It is never
## inferred from a dialog title, which is localized, edited and can omit the
## word "Sculpt" entirely.
func _ask_mask_preset_choice(domain: String, entries: Array, title: String) -> int:
	_active_preset_domain = domain
	if mask_preset_input.is_valid():
		var call_names: Array = []
		for entry: Dictionary in entries:
			call_names.append(String(entry["name"]))
		return int(mask_preset_input.call(title, "Choose preset", call_names))
	_show_preset_prompt("choice", title, entries, "", domain)
	var result: Variant = await preset_prompt_done
	return -1 if result == null else int(result)


func _confirm_preset_replace(label: String) -> bool:
	_show_preset_prompt("replace", label)
	var result: Variant = await preset_prompt_done
	return result == true


func set_mask_preset_root(path: String) -> void:
	_cancel_preset_prompt()
	mask_presets.root = path
	_preset_metadata_cache.clear()
	_preset_signature.clear()
	_preset_probe_at.clear()
	_refresh_mask_presets("sculpt")
	_refresh_mask_presets("color")


## The index argument is only the entry point. The layer is identified by its
## UID from the moment the action starts, so a reorder, deletion or document
## rebind during an open prompt can never retarget the mutation.
func _handle_mask_preset_action(domain: String, index: int, action: int) -> void:
	if _preset_action_busy:
		_mask_status(domain).text = "[ERR] Finish the open preset prompt before starting another preset action."
		return
	if document == null or not MaskPresets.valid_domain(domain):
		return
	var stack: Array = document.sculpt_layers if domain == "sculpt" else document.color_layers
	if index < 0 or index >= stack.size():
		return
	var action_doc := document
	var action_uid := int((stack[index] as Dictionary)["uid"])
	_preset_action_busy = true
	await _run_mask_preset_action(action_doc, domain, action_uid, action)
	_preset_action_busy = false


## Stable context resolution after every await. The originating document must
## still be bound, no edit gesture may be in flight and the UID must still
## resolve to a live layer of the same domain.
func _preset_target_index(action_doc: Document, domain: String, uid: int) -> int:
	if action_doc == null or document != action_doc:
		_mask_status(domain).text = "[ERR] Preset action cancelled: the document changed."
		return -1
	if action_doc.package == null:
		_mask_status(domain).text = "[ERR] Preset action cancelled: the map is closed."
		return -1
	if action_doc.has_active_edit_gesture():
		_mask_status(domain).text = "[ERR] Finish the current edit gesture before applying presets."
		return -1
	var index := action_doc.sculpt_index_by_uid(uid) if domain == "sculpt" else action_doc.color_index_by_uid(uid)
	if index < 0:
		_mask_status(domain).text = "[ERR] Preset action cancelled: the target %s layer no longer exists." % [
			"Sculpt" if domain == "sculpt" else "Color"]
		return -1
	return index


## Rename/Delete are global library mutations: after the user picked a record
## they need no live layer. Their completion must still never be reported on a
## document the panel has since been rebound to.
func _report_preset_library_change(action_doc: Document, domain: String, message: String) -> void:
	if action_doc != null and document == action_doc:
		mask_actions_applied.emit(domain, message)
	else:
		_mask_status(domain).text = message


func _run_mask_preset_action(action_doc: Document, domain: String, action_uid: int, action: int) -> void:
	match action:
		7:
			var save_name := await _ask_mask_preset_name("Save Mask Preset", "Preset name")
			if save_name.is_empty():
				return
			var save_index := _preset_target_index(action_doc, domain, action_uid)
			if save_index < 0:
				return
			# The confirmation is bound to the exact bytes the user is looking at,
			# so a record replaced while the prompt is open is never overwritten.
			var save_expect := mask_presets.record_identity(domain, save_name)
			# Any existing file at the canonical path needs an explicit Replace,
			# including one that cannot be read: a corrupt record is still user data.
			if String(save_expect.get("state", MaskPresets.STATE_ABSENT)) != MaskPresets.STATE_ABSENT \
					and not await _confirm_preset_replace("Replace preset '%s'?" % save_name):
				return
			save_index = _preset_target_index(action_doc, domain, action_uid)
			if save_index < 0:
				return
			var save_payload := action_doc.copy_mask(domain, save_index)
			if save_payload.is_empty():
				_mask_status(domain).text = "[ERR] " + action_doc.error
				return
			if not mask_presets.save(domain, save_name, save_payload, "", save_expect):
				# refresh() rewrites the status line, so the refusal is reported last.
				var save_error := mask_presets.error
				_invalidate_preset_metadata(domain)
				refresh()
				_mask_status(domain).text = "[ERR] " + save_error
				return
			_invalidate_preset_metadata(domain)
			refresh()
			mask_actions_applied.emit(domain, "%s mask preset '%s' saved (no Undo)." % [
				"Sculpt" if domain == "sculpt" else "Color", save_name])
		8:
			var apply_entries: Array = _mask_preset_entries[domain]
			if apply_entries.is_empty():
				return
			var apply_chosen := await _ask_mask_preset_choice(domain, apply_entries, "Apply Mask Preset")
			if apply_chosen < 0 or apply_chosen >= apply_entries.size():
				return
			var apply_name := String((apply_entries[apply_chosen] as Dictionary)["name"])
			var apply_payload := mask_presets.load_preset(domain, apply_name)
			if apply_payload.is_empty():
				_mask_status(domain).text = "[ERR] " + mask_presets.error
				return
			var apply_index := _preset_target_index(action_doc, domain, action_uid)
			if apply_index < 0:
				return
			var apply_history := action_doc.undo_stack.size()
			if not action_doc.apply_mask_preset(domain, apply_index, apply_payload):
				_mask_status(domain).text = "[ERR] " + action_doc.error
				return
			refresh()
			mask_actions_applied.emit(domain, "%s mask preset '%s' applied (%s)." % [
				"Sculpt" if domain == "sculpt" else "Color", apply_name,
				"one Undo" if action_doc.undo_stack.size() > apply_history else "no change"])
		9:
			var rename_entries: Array = _mask_preset_entries[domain]
			if rename_entries.is_empty():
				return
			var rename_chosen := await _ask_mask_preset_choice(domain, rename_entries, "Rename Mask Preset")
			if rename_chosen < 0 or rename_chosen >= rename_entries.size():
				return
			var old_name := String((rename_entries[rename_chosen] as Dictionary)["name"])
			var old_identity := mask_presets.record_identity(domain, old_name)
			var new_name := await _ask_mask_preset_name("Rename Mask Preset", "New name")
			if new_name.is_empty():
				return
			if not mask_presets.rename(domain, old_name, new_name, old_identity):
				var rename_error := mask_presets.error
				_invalidate_preset_metadata(domain)
				refresh()
				_mask_status(domain).text = "[ERR] " + rename_error
				return
			_invalidate_preset_metadata(domain)
			refresh()
			_report_preset_library_change(action_doc, domain, "%s mask preset renamed to '%s' (no Undo)." % [
				"Sculpt" if domain == "sculpt" else "Color", new_name])
		10:
			var delete_entries: Array = _mask_preset_entries[domain]
			if delete_entries.is_empty():
				return
			var delete_chosen := await _ask_mask_preset_choice(domain, delete_entries, "Delete Preset")
			if delete_chosen < 0 or delete_chosen >= delete_entries.size():
				return
			var delete_name := String((delete_entries[delete_chosen] as Dictionary)["name"])
			# Deleting binds to the record's bytes, never to its name alone.
			var delete_identity := mask_presets.record_identity(domain, delete_name)
			if not await _confirm_preset_replace("Delete preset '%s'?" % delete_name):
				return
			if not mask_presets.delete(domain, delete_name, delete_identity):
				var delete_error := mask_presets.error
				_invalidate_preset_metadata(domain)
				refresh()
				_mask_status(domain).text = "[ERR] " + delete_error
				return
			_invalidate_preset_metadata(domain)
			refresh()
			_report_preset_library_change(action_doc, domain, "%s mask preset '%s' deleted (no Undo)." % [
				"Sculpt" if domain == "sculpt" else "Color", delete_name])

func _setup_mask_thumbnail(target: TextureRect, domain: String) -> void:
	target.custom_minimum_size = Vector2(48, 48)
	target.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	target.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	target.tooltip_text = "Selected %s mask: 64x64 preview of the effective strength (default plus overrides)." % domain


## Thumbnails regenerate only when the domain's layer revision moved, and each
## one is a bounded 64x64 raster, so a tiny dab never repaints the whole map.
func _prune_mask_thumb_cache() -> void:
	if document == null:
		_mask_thumb_cache.clear()
		return
	var live_sculpt: Dictionary = {}
	var live_color: Dictionary = {}
	for layer in document.sculpt_layers:
		live_sculpt[int((layer as Dictionary)["uid"])] = true
	for layer in document.color_layers:
		live_color[int((layer as Dictionary)["uid"])] = true
	for key: Variant in _mask_thumb_cache.keys():
		var text := String(key)
		var uid := int(text.get_slice(":", 1))
		var live: Dictionary = live_sculpt if text.begins_with("sculpt:") else live_color
		if not live.has(uid):
			_mask_thumb_cache.erase(key)


func _update_mask_thumbnail(domain: String, index: int, target: TextureRect) -> void:
	if document == null or index < 0:
		target.texture = null
		target.visible = false
		return
	var stack: Array = document.sculpt_layers if domain == "sculpt" else document.color_layers
	if stack.is_empty():
		target.texture = null
		target.visible = false
		return
	index = clampi(index, 0, stack.size() - 1)
	var layer: Dictionary = stack[index]
	var uid := int(layer["uid"])
	var revision := document.sculpt_revision if domain == "sculpt" else document.color_revision
	var key := "%s:%d" % [domain, uid]
	var cached: Variant = _mask_thumb_cache.get(key, null)
	if cached is Dictionary and int((cached as Dictionary).get("revision", -1)) == revision:
		var reuse: Texture2D = (cached as Dictionary).get("texture", null) as Texture2D
		target.texture = reuse
		target.visible = (reuse != null)
		return
	var texture: Texture2D = MaskThumbnail.build(layer.get("mask", null), document.package.terrain.dimensions)
	_mask_thumb_cache[key] = {"revision": revision, "texture": texture}
	target.texture = texture
	target.visible = (texture != null)


func _mask_status(domain: String) -> Label:
	return sculpt_status if domain == "sculpt" else color_status


func is_mask_grayscale_active() -> bool:
	return not active_grayscale_domain.is_empty()


func set_mask_grayscale_active(domain: String) -> void:
	if active_grayscale_domain == domain and sculpt_mask_gray.button_pressed == (domain == "sculpt") \
			and color_mask_gray.button_pressed == (domain == "color"):
		return
	_rebuilding = true
	active_grayscale_domain = domain
	sculpt_mask_gray.set_pressed_no_signal(domain == "sculpt")
	color_mask_gray.set_pressed_no_signal(domain == "color")
	_rebuilding = false


func _sync_grayscale_state() -> void:
	if document == null or document.preview_owner != "mask_grayscale":
		set_mask_grayscale_active("")
		return
	set_mask_grayscale_active(document.mask_grayscale_domain())


func _update_grayscale_selection(domain: String) -> void:
	if not is_mask_grayscale_active() or document == null:
		return
	if document.show_mask_grayscale(domain):
		set_mask_grayscale_active(domain)
	else:
		_sync_grayscale_state()


func _on_mask_action(domain: String, action: int) -> void:
	if document == null:
		return
	_active_preset_domain = domain
	if action >= 11:
		_handle_mask_rect_action(action, domain)
		return
	var sculpt := domain == "sculpt"
	var uid := document.active_sculpt_uid if sculpt else document.active_color_uid
	var index := document.sculpt_index_by_uid(uid) if sculpt else document.color_index_by_uid(uid)
	if index < 0:
		return
	if action == 4:
		_copy_mask(domain, index)
		return
	if action == 5:
		_paste_mask(domain, index)
		return
	if action == 6:
		_duplicate_mask(domain, index)
		return
	if action >= 7:
		_handle_mask_preset_action(domain, index, action)
		return
	var layer_data: Dictionary = document.sculpt_layers[index] if sculpt else document.color_layers[index]
	if uid != int(layer_data["uid"]) or not (layer_data.get("mask", null) is Dictionary):
		return
	var ok := false
	var label := ""
	match action:
		0:
			ok = document.fill_sculpt_mask(index, 1.0) if sculpt else document.fill_color_mask(index, 1.0)
			label = "Fill White"
		1:
			ok = document.fill_sculpt_mask(index, 0.0) if sculpt else document.fill_color_mask(index, 0.0)
			label = "Fill Black"
		2:
			ok = document.clear_sculpt_mask_overrides(index) if sculpt else document.clear_color_mask_overrides(index)
			label = "Clear Overrides"
		3:
			ok = document.invert_sculpt_mask(index) if sculpt else document.invert_color_mask(index)
			label = "Invert"
	if not ok:
		var target_status := sculpt_status if sculpt else color_status
		target_status.text = "[ERR] " + document.error
		return
	refresh()
	var message := "%s mask %s: %s." % ["Sculpt" if sculpt else "Color", label, String(layer_data.get("name", "layer"))]
	mask_actions_applied.emit(domain, message)


## Copy is read-only: it never mutates the document, never records history and
## never keeps a reference into the live layer stack.
func _copy_mask(domain: String, index: int) -> void:
	var payload := document.copy_mask(domain, index)
	if payload.is_empty():
		_mask_status(domain).text = "[ERR] " + document.error
		return
	mask_clipboard = payload
	refresh()
	mask_actions_applied.emit(domain, "%s mask copied (default %d%%, %d overrides, no Undo)." % [
		"Sculpt" if domain == "sculpt" else "Color",
		int(round(float(payload["default"]) * 100.0)), (payload["samples"] as Dictionary).size()])
	refresh()


## Paste is one Undo step, or none at all when the target already matches the
## clipboard. Refusal leaves the layer, history and preview untouched.
func _paste_mask(domain: String, index: int) -> void:
	if mask_clipboard.is_empty():
		_mask_status(domain).text = "[ERR] Copy a mask before pasting."
		return
	var history := document.undo_stack.size()
	if not document.paste_mask(domain, index, mask_clipboard):
		_mask_status(domain).text = "[ERR] " + document.error
		return
	refresh()
	var changed := document.undo_stack.size() > history
	mask_actions_applied.emit(domain, "%s mask pasted (%s)." % [
		"Sculpt" if domain == "sculpt" else "Color", "one Undo" if changed else "no change"])


## Duplicate Mask creates an independent layer carrying a deep copy of the
## selected mask, so two layers never share one mutable mask dictionary.
func _duplicate_mask(domain: String, index: int) -> void:
	var created := document.duplicate_mask_layer(domain, index)
	if created < 0:
		_mask_status(domain).text = "[ERR] " + document.error
		return
	refresh()
	mask_actions_applied.emit(domain, "%s mask duplicated into independent layer %d." % [
		"Sculpt" if domain == "sculpt" else "Color", created + 1])


func _on_mask_gray_toggled(domain: String, on: bool) -> void:
	if _rebuilding or document == null:
		return
	if on:
		if not document.show_mask_grayscale(domain):
			_sync_grayscale_state()
			var target_status := sculpt_status if domain == "sculpt" else color_status
			target_status.text = "[ERR] " + document.error
			return
		set_mask_grayscale_active(domain)
	else:
		if document.preview_owner == "mask_grayscale":
			document.exit_mask_grayscale()
		set_mask_grayscale_active("")
	_sync_grayscale_state()
	mask_grayscale_toggled.emit(active_grayscale_domain)


func set_draft_status(has_draft: bool, has_conflict: bool, detail: String = "") -> void:
	if has_conflict:
		draft_banner.text = detail if not detail.is_empty() else "[CONFLICT] Node Graph has uncommitted draft edits. Resolve in Nodes."
		draft_banner.visible = true
	elif has_draft:
		draft_banner.text = detail if not detail.is_empty() else "[DRAFT] Uncommitted Node Graph edits active. Use Keep Layers in Nodes to commit."
		draft_banner.visible = true
	else:
		draft_banner.text = ""
		draft_banner.visible = false


func refresh(select_idx: int = -1) -> void:
	_rebuilding = true
	layer_list.clear()
	if document == null:
		var open_reason := "Open a map first (Open or New Map) to manage procedural layers."
		for ctrl: Control in [add_btn, remove_btn, up_btn, down_btn, enabled_check, opacity_field,
				edit_graph_btn, preview_btn, bake_btn, sculpt_add_btn, sculpt_del_btn, sculpt_dup_btn,
				sculpt_solo_btn, sculpt_preview_btn, sculpt_bake_btn, color_add_btn, color_del_btn,
				color_dup_btn, color_solo_btn, color_up_btn, color_down_btn, color_visible, color_opacity]:
			_set_tip_state(ctrl, false, open_reason)
		sculpt_solo_btn.set_pressed_no_signal(false)
		color_solo_btn.set_pressed_no_signal(false)
		color_status.text = ""
		_refresh_sculpt_list()
		_refresh_color_list()
		_refresh_shader_and_export_report()
		status_label.text = "Open a map to manage procedural layers."
		_rebuilding = false
		return

	document.ensure_layer_uids()
	_sync_grayscale_state()
	_prune_mask_thumb_cache()
	if select_idx >= 0:
		selected_index = select_idx
	selected_index = clampi(selected_index, 0, document.layers.size() - 1)

	for i in document.layers.size():
		var item: Dictionary = document.layers[i]
		var on_str := "[ON]" if bool(item.get("enabled", true)) else "[OFF]"
		var op_val := _opacity_preview_value if (_opacity_gesture_active and i == _opacity_gesture_index and is_finite(_opacity_preview_value)) else float(item.get("opacity", 1.0))
		var pct := int(round(op_val * 100.0))
		var ch := _layer_channels(item)
		var prev_tag := " *" if (_opacity_gesture_active and i == _opacity_gesture_index) else ""
		layer_list.add_item("%s Layer %d · %d%%%s · %s" % [on_str, i + 1, pct, prev_tag, ch])
	layer_list.select(selected_index)

	var cur: Dictionary = document.layers[selected_index]
	_set_tip_state(enabled_check, true, "")
	enabled_check.set_pressed_no_signal(bool(cur.get("enabled", true)))
	_set_tip_state(opacity_field, true, "")
	if not _opacity_gesture_active:
		opacity_field.set_value_no_signal(float(cur.get("opacity", 1.0)))

	_set_tip_state(add_btn, document.layers.size() < Graph.MAX_LAYERS, "Layer stack limit reached (%d)." % Graph.MAX_LAYERS)
	_set_tip_state(remove_btn, document.layers.size() > 1, "The stack always keeps at least one layer.")
	_set_tip_state(up_btn, selected_index > 0, "This layer is already first in the stack.")
	_set_tip_state(down_btn, selected_index < document.layers.size() - 1, "This layer is already last in the stack.")
	_set_tip_state(edit_graph_btn, true, "")
	_set_tip_state(preview_btn, true, "")
	_set_tip_state(bake_btn, document.has_preview(), "Nothing to bake; click Preview first.")
	status_label.text = "%d procedural layer(s) (rev %d). Undoable stack; bakes to native TER on Bake." % [document.layers.size(), document.layer_stack_revision]
	var sculpt_count := document.sculpt_layers.size()
	_set_tip_state(sculpt_add_btn, sculpt_count < 8, "Sculpt layer limit reached (8).")
	_set_tip_state(sculpt_del_btn, sculpt_count > 0, "No sculpt layer to delete.")
	_set_tip_state(sculpt_preview_btn, sculpt_count > 0, "Add a sculpt layer first.")
	var sculpt_bake_ok := document.has_preview() and document.preview_owner == "sculpt"
	_set_tip_state(sculpt_bake_btn, sculpt_bake_ok,
		"Run Sculpt Preview first." if not document.has_preview() else "The active preview is not a Sculpt preview.")
	var active_sculpt := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active_sculpt >= 0:
		var sc: Dictionary = document.sculpt_layers[active_sculpt]
		var mask_data: Variant = sc.get("mask", null)
		var mask_text := "no mask"
		if mask_data is Dictionary:
			var mask: Dictionary = mask_data
			var sample_count := int((mask["samples"] as Dictionary).size())
			mask_text = "mask %s default %d%% · %d overrides" % [
				"on" if bool(mask["enabled"]) else "off",
				int(round(float(mask["default"]) * 100.0)), sample_count]
		var mode_text := " · MASK PAINTING" if document.sculpt_mask_stroke_active else ""
		sculpt_status.text = "Sculpt layer %d/%d: %d deltas · opacity %d%% · %s · %s%s" % [
			active_sculpt + 1, sculpt_count, (sc["deltas"] as Dictionary).size(),
			int(round(float(sc["opacity"]) * 100.0)), "enabled" if bool(sc["enabled"]) else "disabled",
			mask_text, mode_text]
	else:
		sculpt_status.text = "No sculpt layer. Add one, then use Raise/Lower brush; original TER stays untouched until Sculpt Bake."
	_refresh_sculpt_list()
	_refresh_color_list()
	_refresh_shader_and_export_report()
	_rebuilding = false


static func _layer_channels(item: Dictionary) -> String:
	var links: Dictionary = item.get("links", {})
	var tags: Array[String] = []
	var h_links: Array = links.get(Graph.OUTPUT, [])
	if not h_links.is_empty() and not String(h_links[0]).is_empty():
		tags.append("H")
	var c_links: Array = links.get(Graph.COLOR_OUTPUT, [])
	if not c_links.is_empty() and not String(c_links[0]).is_empty():
		tags.append("C")
	var t_links: Array = links.get(Graph.TILE_OUTPUT, [])
	if not t_links.is_empty() and not String(t_links[0]).is_empty():
		tags.append("T")
	return "/".join(tags) if not tags.is_empty() else "unlinked"


func _on_select(index: int) -> void:
	if _rebuilding or document == null:
		return
	if _opacity_gesture_active:
		opacity_field.cancel_gesture()
	selected_index = clampi(index, 0, document.layers.size() - 1)
	refresh(selected_index)
	layer_selected.emit(selected_index)


func _on_add() -> void:
	if document == null:
		return
	if _opacity_gesture_active:
		opacity_field.cancel_gesture()
	var added_idx := document.add_procedural_layer()
	if added_idx < 0:
		status_label.text = "[ERR] " + document.error
		return
	selected_index = added_idx
	refresh(selected_index)
	layers_mutated.emit("Added procedural Layer %d." % (selected_index + 1))
	layer_selected.emit(selected_index)


func _on_remove() -> void:
	if document == null:
		return
	if _opacity_gesture_active:
		opacity_field.cancel_gesture()
	var target_sel := mini(selected_index, maxi(0, document.layers.size() - 2))
	if not document.remove_procedural_layer(selected_index):
		status_label.text = "[ERR] " + document.error
		return
	selected_index = clampi(target_sel, 0, document.layers.size() - 1)
	refresh(selected_index)
	layers_mutated.emit("Removed procedural layer (%d remaining)." % document.layers.size())
	layer_selected.emit(selected_index)


func _on_move(delta: int) -> void:
	if document == null:
		return
	if _opacity_gesture_active:
		opacity_field.cancel_gesture()
	var next := selected_index + delta
	if next < 0 or next >= document.layers.size():
		return
	if not document.move_procedural_layer(selected_index, next):
		status_label.text = "[ERR] " + document.error
		return
	selected_index = next
	refresh(selected_index)
	layers_mutated.emit("Moved procedural layer to slot %d." % (selected_index + 1))
	layer_selected.emit(selected_index)


func _on_enabled_toggled(on: bool) -> void:
	if _rebuilding or document == null or selected_index >= document.layers.size():
		return
	if not document.set_procedural_layer_enabled(selected_index, on):
		refresh(selected_index)
		status_label.text = "[ERR] " + document.error
		return
	refresh(selected_index)
	layers_mutated.emit("Layer %d %s." % [selected_index + 1, "enabled" if on else "disabled"])


func _on_opacity_gesture_started(_initial_val: float) -> void:
	if _rebuilding or document == null or selected_index < 0 or selected_index >= document.layers.size():
		return
	_opacity_gesture_active = true
	_opacity_gesture_index = selected_index
	_opacity_gesture_initial = float(document.layers[selected_index].get("opacity", 1.0))
	_opacity_preview_value = _opacity_gesture_initial


func _on_opacity_preview_changed(val: float) -> void:
	if _rebuilding or not _opacity_gesture_active or document == null:
		return
	if _opacity_gesture_index < 0 or _opacity_gesture_index >= document.layers.size():
		return
	_opacity_preview_value = clampf(val, 0.0, 1.0)
	var item: Dictionary = document.layers[_opacity_gesture_index]
	var on_str := "[ON]" if bool(item.get("enabled", true)) else "[OFF]"
	var pct := int(round(_opacity_preview_value * 100.0))
	var ch := _layer_channels(item)
	if _opacity_gesture_index < layer_list.item_count:
		layer_list.set_item_text(_opacity_gesture_index, "%s Layer %d · %d%% * · %s" % [on_str, _opacity_gesture_index + 1, pct, ch])
	status_label.text = "Previewing Layer %d opacity %d%% (release to commit, Esc to cancel)." % [_opacity_gesture_index + 1, pct]


func _on_opacity_committed(_initial_val: float, final_val: float) -> void:
	var idx := _opacity_gesture_index if _opacity_gesture_active else selected_index
	_opacity_gesture_active = false
	_opacity_gesture_index = -1
	_opacity_preview_value = NAN
	_commit_opacity(idx, final_val)


func _on_opacity_cancelled(_restored_val: float) -> void:
	var restored := _opacity_gesture_initial
	_opacity_gesture_active = false
	_opacity_gesture_index = -1
	_opacity_preview_value = NAN
	if document != null and selected_index >= 0 and selected_index < document.layers.size():
		restored = float(document.layers[selected_index].get("opacity", restored))
	_rebuilding = true
	opacity_field.set_value_no_signal(restored)
	_rebuilding = false
	refresh(selected_index)
	status_label.text = "Opacity edit cancelled (restored %.0f%%)." % (restored * 100.0)


func _on_opacity_gesture_ended(_committed: bool) -> void:
	if _opacity_gesture_active:
		_opacity_gesture_active = false
		_opacity_gesture_index = -1
		_opacity_preview_value = NAN
		refresh(selected_index)


func _on_opacity_value_changed(val: float) -> void:
	if _rebuilding or _opacity_gesture_active or opacity_field.is_gesture_active():
		return
	_commit_opacity(selected_index, val)


func _commit_opacity(idx: int, val: float) -> void:
	if document == null or idx < 0 or idx >= document.layers.size():
		return
	var clamped := clampf(val, 0.0, 1.0)
	var before := float(document.layers[idx].get("opacity", 1.0))
	if is_equal_approx(before, clamped):
		refresh(idx)
		return
	if not document.set_procedural_layer_opacity(idx, clamped):
		refresh(idx)
		status_label.text = "[ERR] " + document.error
		return
	refresh(idx)
	layers_mutated.emit("Layer %d opacity %.0f%%." % [idx + 1, clamped * 100.0])


func _refresh_sculpt_list() -> void:
	sculpt_list.clear()
	if document == null:
		var open_reason := "Open a map first (Open or New Map) to manage procedural layers."
		for ctrl: Control in [sculpt_visible, sculpt_opacity, sculpt_dup_btn, sculpt_solo_btn,
				sculpt_up_btn, sculpt_down_btn, sculpt_mask_btn, sculpt_mask_enabled,
				sculpt_mask_actions, sculpt_mask_gray, sculpt_rename]:
			_set_tip_state(ctrl, false, open_reason)
		sculpt_solo_btn.set_pressed_no_signal(false)
		sculpt_mask_thumb.texture = null
		sculpt_mask_thumb.visible = false
		return
	for i in document.sculpt_layers.size():
		var sc: Dictionary = document.sculpt_layers[i]
		var label := "%s · %d samples · %d%%%s" % [
			String(sc.get("name", "Sculpt %d" % (i + 1))),
			(sc["deltas"] as Dictionary).size(),
			int(round(float(sc["opacity"]) * 100.0)),
			"" if bool(sc["enabled"]) else " · hidden"]
		sculpt_list.add_item(label)
		if int(sc["uid"]) == document.active_sculpt_uid:
			sculpt_list.select(i)
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	var select_reason := "Select a sculpt layer first."
	_set_tip_state(sculpt_rename, active >= 0, select_reason)
	if active >= 0 and not sculpt_rename.has_focus():
		sculpt_rename.text = String((document.sculpt_layers[active] as Dictionary).get("name", ""))
	_set_tip_state(sculpt_up_btn, active > 0, select_reason if active < 0 else "This sculpt layer is already first.")
	_set_tip_state(sculpt_down_btn, active >= 0 and active < document.sculpt_layers.size() - 1,
		select_reason if active < 0 else "This sculpt layer is already last.")
	_set_tip_state(sculpt_visible, active >= 0, select_reason)
	_set_tip_state(sculpt_opacity, active >= 0, select_reason)
	_set_tip_state(sculpt_dup_btn, active >= 0 and document.sculpt_layers.size() < 8,
		select_reason if active < 0 else "Sculpt layer limit reached (8).")
	_set_tip_state(sculpt_solo_btn, active >= 0, select_reason)
	sculpt_solo_btn.set_pressed_no_signal(active >= 0
		and document.sculpt_solo_uid == int((document.sculpt_layers[active] as Dictionary)["uid"]))
	_set_tip_state(sculpt_mask_btn, active >= 0, select_reason)
	_set_tip_state(sculpt_mask_enabled, false, select_reason)
	if active >= 0:
		var cur: Dictionary = document.sculpt_layers[active]
		sculpt_visible.set_pressed_no_signal(bool(cur["enabled"]))
		if not _sculpt_opacity_gesture_active:
			sculpt_opacity.set_value_no_signal(float(cur["opacity"]))
	var mask_data: Variant = null if active < 0 else (document.sculpt_layers[active] as Dictionary).get("mask", null)
	_update_mask_thumbnail("sculpt", active, sculpt_mask_thumb)
	sculpt_mask_btn.text = "− Mask" if mask_data != null else "+ Mask"
	var mask_reason := select_reason if active < 0 else "Add a mask to the active sculpt layer first."
	_set_tip_state(sculpt_mask_enabled, active >= 0 and mask_data != null, mask_reason)
	_sync_mask_action_items(sculpt_mask_actions, "sculpt", mask_data != null, active >= 0)
	_set_tip_state(sculpt_mask_gray, mask_data != null or sculpt_mask_gray.button_pressed, mask_reason)
	sculpt_mask_enabled.set_pressed_no_signal(mask_data != null and bool((mask_data as Dictionary)["enabled"]))



func _on_sculpt_selected(index: int) -> void:
	if _rebuilding or document == null or index < 0 or index >= document.sculpt_layers.size():
		return
	if document.set_active_sculpt_layer(index):
		_update_grayscale_selection("sculpt")
		refresh()
		layers_mutated.emit("Active sculpt layer selected.")


func _on_sculpt_visible_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active >= 0 and document.set_sculpt_layer_enabled(active, on):
		refresh()
		layers_mutated.emit("Sculpt layer visibility changed.")


func _on_sculpt_mask_toggled() -> void:
	if document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active < 0:
		return
	var has_mask: bool = (document.sculpt_layers[active] as Dictionary).get("mask", null) != null
	var ok := document.remove_sculpt_mask(active) if has_mask else document.add_sculpt_mask(active, 0.0)
	if not ok:
		sculpt_status.text = "[ERR] " + document.error
	refresh()
	layers_mutated.emit("Sculpt mask toggled.")


func _on_sculpt_mask_enabled_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active >= 0 and document.set_sculpt_mask_enabled(active, on):
		refresh()
		layers_mutated.emit("Sculpt mask visibility changed.")


func _on_sculpt_opacity_gesture_started(_initial: float) -> void:
	if _rebuilding or document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active < 0:
		_cancel_sculpt_opacity_gesture_admission("Select a valid sculpt layer before changing opacity.")
		return
	if not document.begin_sculpt_opacity_preview(active):
		_cancel_sculpt_opacity_gesture_admission(document.error)
		return
	_sculpt_opacity_gesture_active = true
	_sculpt_opacity_gesture_uid = int((document.sculpt_layers[active] as Dictionary)["uid"])
	_sculpt_opacity_initial = float((document.sculpt_layers[active] as Dictionary)["opacity"])


func _cancel_sculpt_opacity_gesture_admission(reason: String) -> void:
	if sculpt_opacity.is_gesture_active():
		sculpt_opacity.cancel_gesture()
	var detail := reason if not reason.is_empty() else "Sculpt opacity gesture refused."
	sculpt_status.text = "[ERR] " + detail


func _on_sculpt_opacity_preview_changed(value: float) -> void:
	if _rebuilding or not _sculpt_opacity_gesture_active or document == null:
		return
	var value_clamped := clampf(value, 0.0, 1.0)
	if not document.preview_sculpt_layer_opacity(_sculpt_opacity_gesture_uid, value_clamped):
		_cancel_sculpt_opacity_gesture_admission("Document refused the sculpt opacity preview.")
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active >= 0 and active < sculpt_list.item_count:
		var sc: Dictionary = document.sculpt_layers[active]
		var label := "%s · %d samples · %d%% *%s" % [
			String(sc.get("name", "Sculpt %d" % (active + 1))),
			(sc["deltas"] as Dictionary).size(),
			int(round(value_clamped * 100.0)),
			"" if bool(sc["enabled"]) else " · hidden"]
		sculpt_list.set_item_text(active, label)
	sculpt_status.text = "Previewing sculpt opacity %d%% (release to commit, Esc to cancel)." % int(round(value_clamped * 100.0))


func _on_sculpt_opacity_committed(_initial: float, final_val: float) -> void:
	if not _sculpt_opacity_gesture_active or document == null:
		return
	var uid := _sculpt_opacity_gesture_uid
	_sculpt_opacity_gesture_active = false
	_sculpt_opacity_gesture_uid = -1
	if not document.commit_sculpt_opacity_preview(uid, clampf(final_val, 0.0, 1.0)):
		refresh()
		return
	refresh()


func _on_sculpt_opacity_cancelled(_restored: float) -> void:
	if not _sculpt_opacity_gesture_active:
		return
	_sculpt_opacity_gesture_active = false
	var uid := _sculpt_opacity_gesture_uid
	_sculpt_opacity_gesture_uid = -1
	if document != null:
		document.cancel_sculpt_opacity_preview(uid)
	refresh()


## SliderField emits gesture_ended for zero-change gestures too; commit and
## cancel callbacks do not. Close the document-level preview here so a click
## with no movement cannot leave opacity gesture state armed.
func _on_sculpt_opacity_gesture_ended(_committed: bool) -> void:
	if not _sculpt_opacity_gesture_active or document == null:
		return
	_sculpt_opacity_gesture_active = false
	var uid := _sculpt_opacity_gesture_uid
	_sculpt_opacity_gesture_uid = -1
	document.cancel_sculpt_opacity_preview(uid)
	refresh()


func _on_sculpt_activated(index: int) -> void:
	if _rebuilding or document == null or index < 0 or index >= document.sculpt_layers.size():
		return
	_on_sculpt_selected(index)
	sculpt_rename.text = String((document.sculpt_layers[index] as Dictionary).get("name", ""))
	sculpt_rename.grab_focus()
	sculpt_rename.select_all()


func _on_sculpt_rename_submitted(text: String) -> void:
	if document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active < 0:
		return
	if String((document.sculpt_layers[active] as Dictionary).get("name", "")) != text.strip_edges():
		if not document.rename_sculpt_layer(active, text):
			sculpt_status.text = "[ERR] " + document.error
	refresh()


func _on_sculpt_rename_focus_exit() -> void:
	_on_sculpt_rename_submitted(sculpt_rename.text)


func _on_sculpt_move(delta: int) -> void:
	if document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	var target := active + delta
	if active < 0 or target < 0 or target >= document.sculpt_layers.size():
		return
	if not document.move_sculpt_layer(active, target):
		sculpt_status.text = "[ERR] " + document.error
		return
	refresh()


## NS23 Wave D: duplicate the active sculpt layer; one Undo step, fresh UID.
func _on_sculpt_duplicate() -> void:
	if document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active < 0:
		return
	if document.duplicate_sculpt_layer(active) < 0:
		sculpt_status.text = "[ERR] " + document.error
		return
	refresh()
	layers_mutated.emit("Duplicated sculpt layer (one Undo step).")


## NS23 Wave D: sculpt solo mirrors the shape solo contract (analysis preview
## only; export and Bake still consume every enabled layer).
func _on_sculpt_solo_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var active := document.sculpt_index_by_uid(document.active_sculpt_uid)
	if active < 0:
		return
	var uid := int((document.sculpt_layers[active] as Dictionary)["uid"])
	if not document.set_sculpt_solo(uid if on else 0):
		sculpt_status.text = "[ERR] " + document.error
		refresh()
		return
	if on:
		sculpt_preview_requested.emit()
	else:
		refresh()
		if document.has_preview() and document.preview_owner == "sculpt":
			sculpt_preview_requested.emit()
		else:
			layers_mutated.emit("Sculpt solo off; every enabled layer composes again.")


func _refresh_color_list() -> void:
	color_list.clear()
	if document == null:
		var open_reason := "Open a map first (Open or New Map) to manage procedural layers."
		for ctrl: Control in [color_visible, color_opacity, color_dup_btn, color_solo_btn,
				color_mask_btn, color_mask_enabled, color_mask_actions, color_mask_gray,
				color_rename, color_add_btn, color_del_btn, color_up_btn, color_down_btn]:
			_set_tip_state(ctrl, false, open_reason)
		color_solo_btn.set_pressed_no_signal(false)
		color_mask_thumb.texture = null
		color_mask_thumb.visible = false
		return
	for i in document.color_layers.size():
		var layer: Dictionary = document.color_layers[i]
		var opacity := float(layer.get("opacity", 1.0))
		if _color_opacity_gesture_active and int(layer["uid"]) == _color_opacity_gesture_uid:
			opacity = float(color_opacity.value)
		var label := "%s Color %d · %d samples · %d%%%s" % [
			"[ON]" if bool(layer.get("enabled", true)) else "[OFF]",
			i + 1, (layer["samples"] as Dictionary).size(),
			int(round(opacity * 100.0)),
			"" if bool(layer.get("enabled", true)) else " · hidden"]
		color_list.add_item(label)
		if int(layer["uid"]) == document.active_color_uid:
			color_list.select(i)
	var active := document.color_index_by_uid(document.active_color_uid)
	var select_reason := "Select a color layer first."
	_set_tip_state(color_rename, active >= 0, select_reason)
	if active >= 0 and not color_rename.has_focus():
		color_rename.text = String((document.color_layers[active] as Dictionary).get("name", ""))
	var color_limit_reason := "Color layer limit reached (8)."
	_set_tip_state(color_add_btn, document.color_layers.size() < 8, color_limit_reason)
	_set_tip_state(color_del_btn, active >= 0, select_reason)
	_set_tip_state(color_dup_btn, active >= 0 and document.color_layers.size() < 8,
		select_reason if active < 0 else color_limit_reason)
	_set_tip_state(color_solo_btn, active >= 0, select_reason)
	color_solo_btn.set_pressed_no_signal(active >= 0
		and document.color_solo_uid == int((document.color_layers[active] as Dictionary)["uid"]))
	_set_tip_state(color_up_btn, active > 0, select_reason if active < 0 else "This color layer is already first.")
	_set_tip_state(color_down_btn, active >= 0 and active < document.color_layers.size() - 1,
		select_reason if active < 0 else "This color layer is already last.")
	_set_tip_state(color_visible, active >= 0, select_reason)
	_set_tip_state(color_opacity, active >= 0, select_reason)
	_set_tip_state(color_mask_btn, active >= 0, select_reason)
	_set_tip_state(color_mask_enabled, false, select_reason)
	_set_tip_state(color_mask_actions, active >= 0, select_reason)
	_set_tip_state(color_mask_gray, active >= 0 or color_mask_gray.button_pressed, select_reason)
	if active >= 0:
		var cur: Dictionary = document.color_layers[active]
		var mask_data: Variant = cur.get("mask", null)
		_update_mask_thumbnail("color", active, color_mask_thumb)
		color_mask_btn.text = "− Mask" if mask_data != null else "+ Mask"
		var mask_reason := "Add a mask to the active color layer first."
		_set_tip_state(color_mask_enabled, mask_data != null, mask_reason)
		_sync_mask_action_items(color_mask_actions, "color", mask_data != null, true)
		_set_tip_state(color_mask_gray, mask_data != null or color_mask_gray.button_pressed, mask_reason)
		color_mask_enabled.set_pressed_no_signal(mask_data != null and bool((mask_data as Dictionary)["enabled"]))
		color_visible.set_pressed_no_signal(bool(cur["enabled"]))
		if not _color_opacity_gesture_active:
			color_opacity.set_value_no_signal(float(cur["opacity"]))
		color_status.text = "Color layer %d/%d: %d sparse RGB samples · %d%% · paint with Color Brush, export composes RGB." % [
			active + 1, document.color_layers.size(), (cur["samples"] as Dictionary).size(),
			int(round(float(cur["opacity"]) * 100.0))]
	else:
		color_status.text = "No color layer. Add one, then select Color Brush; native RGB stays untouched."


func _on_color_add() -> void:
	if document == null or document.add_color_layer() < 0:
		return
	refresh()
	color_layers_mutated.emit("Color layer added.")


func _on_color_remove() -> void:
	if document == null or document.active_color_uid < 0:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if document.remove_color_layer(active):
		refresh()
		color_layers_mutated.emit("Color layer removed.")


func _on_color_selected(index: int) -> void:
	if _rebuilding or document == null or index < 0 or index >= document.color_layers.size():
		return
	if document.set_active_color_layer(index):
		_update_grayscale_selection("color")
		refresh()
		color_layers_mutated.emit("Active color layer selected.")


func _on_color_visible_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active < 0 or not document.set_color_layer_enabled(active, on):
		return
	refresh()
	color_layers_mutated.emit("Color layer visibility changed.")


func _on_color_mask_toggled() -> void:
	if document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active < 0:
		return
	var has_mask: bool = (document.color_layers[active] as Dictionary).get("mask", null) != null
	var ok := document.remove_color_mask(active) if has_mask else document.add_color_mask(active, 0.0)
	if not ok:
		color_status.text = "[ERR] " + document.error
	refresh()
	color_layers_mutated.emit("Color mask toggled.")


func _on_color_mask_enabled_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active < 0:
		return
	if not document.set_color_mask_enabled(active, on):
		color_status.text = "[ERR] " + document.error
	refresh()
	color_layers_mutated.emit("Color mask visibility changed.")


func _on_color_opacity_gesture_started(_initial: float) -> void:
	if document == null:
		color_opacity.cancel_gesture()
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active < 0 or not document.begin_color_opacity_preview(active):
		color_opacity.cancel_gesture()
		return
	_color_opacity_gesture_active = true
	_color_opacity_gesture_uid = document.active_color_uid


func _on_color_opacity_preview_changed(value: float) -> void:
	if not _color_opacity_gesture_active or document == null:
		return
	if not document.preview_color_layer_opacity(_color_opacity_gesture_uid, value):
		_color_opacity_gesture_active = false
		_color_opacity_gesture_uid = -1
		document.cancel_color_opacity_preview()
		color_opacity.cancel_gesture()
		return
	_refresh_color_list()


func _on_color_opacity_committed(_initial: float, value: float) -> void:
	if not _color_opacity_gesture_active or document == null:
		return
	var uid := _color_opacity_gesture_uid
	_color_opacity_gesture_active = false
	_color_opacity_gesture_uid = -1
	if document.commit_color_opacity_preview(uid, value):
		color_layers_mutated.emit("Color layer opacity committed.")
	refresh()


func _on_color_opacity_cancelled(_restored: float) -> void:
	if not _color_opacity_gesture_active or document == null:
		return
	var uid := _color_opacity_gesture_uid
	_color_opacity_gesture_active = false
	_color_opacity_gesture_uid = -1
	document.cancel_color_opacity_preview(uid)
	refresh()


## SliderField emits gesture_ended for zero-change gestures too; commit and
## cancel callbacks do not. Close the document-level preview here so a click
## with no movement cannot leave opacity gesture state armed.
func _on_color_opacity_gesture_ended(_committed: bool) -> void:
	if not _color_opacity_gesture_active or document == null:
		return
	_color_opacity_gesture_active = false
	var uid := _color_opacity_gesture_uid
	_color_opacity_gesture_uid = -1
	document.cancel_color_opacity_preview(uid)
	refresh()


func _on_color_rename_submitted(text: String) -> void:
	if document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active >= 0 and document.rename_color_layer(active, text):
		refresh()
		color_layers_mutated.emit("Color layer renamed.")


func _on_color_move(delta: int) -> void:
	if document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	var target := active + delta
	if active < 0 or target < 0 or target >= document.color_layers.size():
		return
	if not document.move_color_layer(active, target):
		return
	refresh()
	color_layers_mutated.emit("Color layer reordered.")


## NS23 Wave D: duplicate the active color layer; one Undo step, fresh UID.
func _on_color_duplicate() -> void:
	if document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active < 0:
		return
	if document.duplicate_color_layer(active) < 0:
		color_status.text = "[ERR] " + document.error
		return
	refresh()
	color_layers_mutated.emit("Duplicated color layer (one Undo step).")


## NS23 Wave D: color solo mirrors the shape solo contract; composing the
## preview does not change what export writes.
func _on_color_solo_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var active := document.color_index_by_uid(document.active_color_uid)
	if active < 0:
		return
	var uid := int((document.color_layers[active] as Dictionary)["uid"])
	if not document.set_color_solo(uid if on else 0):
		color_status.text = "[ERR] " + document.error
		refresh()
		return
	var composed := document.color_preview()
	refresh()
	if composed:
		color_layers_mutated.emit("Color solo " + ("engaged for the active layer; export still composes every enabled layer." if on else "off; every enabled layer composes again."))
	else:
		color_layers_mutated.emit("Color solo " + ("engaged" if on else "off") + "; preview unchanged: " + document.error)


func _refresh_shader_and_export_report() -> void:
	# Preserve the selected shader layer across the rebuild (item_selected
	# triggers a refresh; clearing the list must not snap selection back to 0).
	var prior_uid := -1
	if document != null:
		var prior_sel := shader_list.get_selected_items()
		if not prior_sel.is_empty():
			var prior_index: int = prior_sel[0]
			if prior_index >= 0 and prior_index < document.shader_layers.size():
				prior_uid = int((document.shader_layers[prior_index] as Dictionary).get("uid", -1))
	shader_list.clear()
	if document == null:
		var open_reason := "Open a map first (Open or New Map) to manage procedural layers."
		for ctrl: Control in [shader_add_btn, shader_edit_btn, shader_toggle_btn, shader_del_btn,
				shader_dup_btn, shader_up_btn, shader_down_btn, shader_rename_btn, shader_opacity]:
			_set_tip_state(ctrl, false, open_reason)
		shader_name_edit.text = ""
		export_effects_label.text = "Open a map to inspect native vs editor-only layer export effects."
		return
	for i in document.shader_layers.size():
		var sl: Dictionary = document.shader_layers[i]
		var on_tag := "[ON]" if bool(sl.get("enabled", true)) else "[OFF]"
		var pct := int(round(float(sl.get("opacity", 1.0)) * 100.0))
		shader_list.add_item("%s %s · %d%%" % [on_tag, String(sl.get("name", "Shader")), pct])
	var select_index := 0
	if prior_uid > 0:
		for i in document.shader_layers.size():
			if int((document.shader_layers[i] as Dictionary).get("uid", -1)) == prior_uid:
				select_index = i
				break
	if shader_list.item_count > 0:
		shader_list.select(select_index)
	var has_sl := not document.shader_layers.is_empty()
	var shader_select_reason := "Add or select a Shader Layer first."
	var shader_limit_reason := "Shader Layer limit reached (%d)." % document.MAX_SHADER_LAYERS
	_set_tip_state(shader_add_btn, document.shader_layers.size() < document.MAX_SHADER_LAYERS, shader_limit_reason)
	_set_tip_state(shader_edit_btn, has_sl, shader_select_reason)
	_set_tip_state(shader_toggle_btn, has_sl, shader_select_reason)
	_set_tip_state(shader_del_btn, has_sl, shader_select_reason)
	_set_tip_state(shader_up_btn, has_sl, shader_select_reason)
	_set_tip_state(shader_down_btn, has_sl, shader_select_reason)
	_set_tip_state(shader_rename_btn, has_sl, shader_select_reason)
	_set_tip_state(shader_dup_btn, has_sl and document.shader_layers.size() < document.MAX_SHADER_LAYERS,
		shader_select_reason if not has_sl else shader_limit_reason)
	_set_tip_state(shader_opacity, has_sl, shader_select_reason)
	var sel_uid := _selected_shader_uid()
	if sel_uid > 0:
		var sel_rec := document.shader_layer_by_uid(sel_uid)
		if not sel_rec.is_empty():
			shader_name_edit.text = String(sel_rec.get("name", ""))
			shader_opacity.set_value_no_signal(round(float(sel_rec.get("opacity", 1.0)) * 100.0))
	else:
		shader_name_edit.text = ""
	var report := document.export_effects_report()
	if report.is_empty():
		export_effects_label.text = "No authored layers or edits yet. Native source files stay untouched."
	else:
		var lines: PackedStringArray = []
		for row: Dictionary in report:
			lines.append("[%s] %s — %s" % [String(row["classification"]), String(row["name"]), String(row["detail"])])
		export_effects_label.text = "\n".join(lines)


func _selected_shader_uid() -> int:
	if document == null or document.shader_layers.is_empty():
		return -1
	var sel := shader_list.get_selected_items()
	var idx := sel[0] if not sel.is_empty() else 0
	if idx < 0 or idx >= document.shader_layers.size():
		return -1
	return int((document.shader_layers[idx] as Dictionary).get("uid", -1))


func _on_shader_add() -> void:
	if document == null:
		return
	var ShaderGraph := preload("res://nodes/shader_graph.gd")
	var uid := document.add_shader_layer("Terrain Shader %d" % document.next_shader_uid, ShaderGraph.make_default_graph())
	if uid > 0:
		refresh()
		shader_layers_mutated.emit("Added Shader Layer #%d." % uid)
		edit_shader_requested.emit(uid)


func _on_shader_edit() -> void:
	var uid := _selected_shader_uid()
	if uid > 0:
		edit_shader_requested.emit(uid)


func _on_shader_toggle() -> void:
	if document == null:
		return
	var uid := _selected_shader_uid()
	if uid <= 0:
		return
	var rec := document.shader_layer_by_uid(uid)
	if not rec.is_empty() and document.set_shader_layer_enabled(uid, not bool(rec.get("enabled", true))):
		refresh()
		shader_layers_mutated.emit("Toggled Shader Layer #%d." % uid)


func _on_shader_del() -> void:
	if document == null:
		return
	var uid := _selected_shader_uid()
	if uid > 0 and document.remove_shader_layer(uid):
		refresh()
		shader_layers_mutated.emit("Removed Shader Layer #%d." % uid)


func _on_shader_move(delta: int) -> void:
	if document == null:
		return
	var uid := _selected_shader_uid()
	if uid <= 0:
		return
	if document.reorder_shader_layer(uid, delta):
		refresh()
		shader_layers_mutated.emit("Reordered Shader Layer #%d." % uid)


## NS23 Wave D: duplicate the selected shader layer; one Undo step, fresh UID.
func _on_shader_duplicate() -> void:
	if document == null:
		return
	var uid := _selected_shader_uid()
	if uid <= 0:
		return
	var new_uid := document.duplicate_shader_layer(uid)
	if new_uid <= 0:
		shader_layers_mutated.emit("Shader duplicate refused: " + document.error)
		return
	refresh()
	shader_layers_mutated.emit("Duplicated Shader Layer #%d as #%d (one Undo step)." % [uid, new_uid])


func _on_shader_rename() -> void:
	if document == null:
		return
	var uid := _selected_shader_uid()
	if uid <= 0:
		return
	var new_name := shader_name_edit.text.strip_edges()
	if new_name.is_empty():
		return
	if document.rename_shader_layer(uid, new_name):
		refresh()
		shader_layers_mutated.emit("Renamed Shader Layer #%d." % uid)
	else:
		shader_name_edit.text = String(document.shader_layer_by_uid(uid).get("name", ""))


func _on_shader_opacity_changed(value: float) -> void:
	if document == null:
		return
	var uid := _selected_shader_uid()
	if uid <= 0:
		return
	if document.set_shader_layer_opacity(uid, clampf(value / 100.0, 0.0, 1.0)):
		refresh()
		shader_layers_mutated.emit("Shader Layer #%d opacity %d%%." % [uid, int(round(value))])
