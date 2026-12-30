extends CanvasLayer
## Gemeinsamer Planbrowser für das Pre-Heist-Menü und das Heist-Pausenmenü.

signal plan_selected(path: String)

const PlanStorageScript = preload("res://assets/scripts/plan_storage.gd")

const BG := Color(0.018, 0.025, 0.027, 1.0)
const PANEL := Color(0.035, 0.043, 0.037, 0.98)
const PANEL_ALT := Color(0.075, 0.073, 0.052, 1.0)
const GOLD := Color(0.91, 0.75, 0.31, 1.0)
const GOLD_DARK := Color(0.49, 0.37, 0.14, 1.0)
const TEXT := Color(0.94, 0.89, 0.71, 1.0)
const MUTED := Color(0.68, 0.64, 0.48, 1.0)
const GREEN := Color(0.15, 0.39, 0.19, 1.0)
const RED := Color(0.43, 0.13, 0.10, 1.0)

var _plan_list: ItemList
var _load_button: Button
var _delete_button: Button
var _empty_label: Label
var _status_label: Label
var _confirmation_dialog: ConfirmationDialog
var _pending_delete_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build_interface()
	_refresh_plan_list()


func _build_interface() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.0, 0.0, 0.0, 0.86)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620.0, 500.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL, GOLD_DARK))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 9)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)

	var heading := _label("LOAD SAVED PLAN", 19, GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)

	# The former close button now deletes the selected plan. BACK remains the
	# unambiguous way to close this dialog without changing saved data.
	_delete_button = _make_button("X", 34, RED, GOLD_DARK)
	_delete_button.custom_minimum_size.x = 42
	_delete_button.tooltip_text = "Delete selected plan and its replay data"
	_delete_button.disabled = true
	_delete_button.pressed.connect(_on_delete_button_pressed)
	header.add_child(_delete_button)

	layout.add_child(_divider(2))

	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(body_scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	body_scroll.add_child(body)

	_plan_list = ItemList.new()
	_plan_list.custom_minimum_size.y = 300.0
	_plan_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plan_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_plan_list.select_mode = ItemList.SELECT_SINGLE
	_plan_list.allow_reselect = true
	_plan_list.item_selected.connect(_update_button_states)
	body.add_child(_plan_list)

	_empty_label = _label(
		"No saved plans found in user://plans.\n\nSave a plan from the Heist pause menu first.",
		13,
		MUTED
	)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size.y = 300.0
	body.add_child(_empty_label)

	_status_label = _label("", 12, MUTED)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status_label)

	layout.add_child(_divider(1))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	layout.add_child(footer)

	_load_button = _make_button("LOAD SELECTED", 38, GREEN, GOLD_DARK)
	_load_button.custom_minimum_size.x = 170
	_load_button.disabled = true
	_load_button.pressed.connect(_on_load_button_pressed)
	footer.add_child(_load_button)

	var back_button := _make_button("BACK", 38, RED, GOLD_DARK)
	back_button.custom_minimum_size.x = 130
	back_button.pressed.connect(_on_back_button_pressed)
	footer.add_child(back_button)

	_confirmation_dialog = ConfirmationDialog.new()
	_confirmation_dialog.title = "Delete saved plan"
	_confirmation_dialog.ok_button_text = "DELETE"
	_confirmation_dialog.cancel_button_text = "CANCEL"
	_confirmation_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_confirmation_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(_confirmation_dialog)


func _refresh_plan_list() -> void:
	_plan_list.clear()

	for plan_path in PlanStorageScript.get_saved_plan_paths():
		var plan_data := PlanStorageScript.load_plan_file(plan_path)
		if plan_data.is_empty():
			continue

		var plan_name := String(plan_data.get(
			"plan_name",
			plan_path.get_file().get_basename()
		))
		var modified_time := FileAccess.get_modified_time(plan_path)
		var modified_label := PlanStorageScript.format_modified_time(modified_time)

		_plan_list.add_item("%s    —    %s" % [plan_name, modified_label])
		_plan_list.set_item_metadata(_plan_list.item_count - 1, plan_path)

	_empty_label.visible = _plan_list.item_count == 0
	_plan_list.visible = _plan_list.item_count > 0
	_status_label.text = ""

	if _plan_list.item_count > 0:
		_plan_list.select(0)

	_update_button_states()


func _update_button_states(_index: int = -1) -> void:
	if not is_instance_valid(_plan_list):
		return

	var has_selection := not _plan_list.get_selected_items().is_empty()
	_load_button.disabled = not has_selection
	_delete_button.disabled = not has_selection


func _on_load_button_pressed() -> void:
	var selected_items := _plan_list.get_selected_items()
	if selected_items.is_empty():
		return

	var selected_path := String(_plan_list.get_item_metadata(selected_items[0]))
	plan_selected.emit(selected_path)
	queue_free()


func _on_delete_button_pressed() -> void:
	var selected_items := _plan_list.get_selected_items()
	if selected_items.is_empty():
		return

	_pending_delete_path = String(_plan_list.get_item_metadata(selected_items[0]))
	var plan_data := PlanStorageScript.load_plan_file(_pending_delete_path)
	var plan_name := String(plan_data.get(
		"plan_name",
		_pending_delete_path.get_file().get_basename()
	))
	_confirmation_dialog.dialog_text = (
		"Delete '%s' and all replay files associated with it?\n\nThis cannot be undone."
		% plan_name
	)
	_confirmation_dialog.popup_centered(Vector2i(430, 170))


func _on_delete_confirmed() -> void:
	if _pending_delete_path.is_empty():
		return

	var deleted_path := _pending_delete_path
	_pending_delete_path = ""
	var deleted_plan_id := PlanStorageScript.get_plan_id_from_path(deleted_path)

	if not PlanStorageScript.delete_plan(deleted_path):
		_status_label.text = "Could not delete the plan or all of its replay data."
		return

	# A plan that was loaded into Pre-Heist must no longer try to read replay
	# files that have just been deleted. Keep its currently selected setup.
	if Global.current_plan_id == deleted_plan_id and Global.replay_plan_loaded:
		Global.current_plan_id = ""
		Global.replay_plan_loaded = false
		Global.load_replay = false

	_refresh_plan_list()
	_status_label.text = "Deleted '%s'." % deleted_plan_id


func _on_back_button_pressed() -> void:
	queue_free()


func _make_button(
	value: String,
	min_height: float,
	background: Color,
	border: Color
) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _button_style(background, border))
	button.add_theme_stylebox_override(
		"hover",
		_button_style(Color(0.16, 0.14, 0.085, 1.0), GOLD)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_button_style(Color(0.20, 0.17, 0.09, 1.0), GOLD)
	)
	button.add_theme_stylebox_override("focus", _button_style(background, GOLD))
	return button


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(0)
	style.content_margin_left = 8
	style.content_margin_top = 7
	style.content_margin_right = 8
	style.content_margin_bottom = 7
	return style


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(0)
	style.content_margin_left = 6
	style.content_margin_top = 4
	style.content_margin_right = 6
	style.content_margin_bottom = 4
	return style


func _divider(height: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = GOLD_DARK
	rect.custom_minimum_size = Vector2(0, height)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
