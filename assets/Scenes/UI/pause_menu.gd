extends VBoxContainer

const BG := Color(0.018, 0.025, 0.027, 1.0)
const GOLD := Color(0.91, 0.75, 0.31, 1.0)
const GOLD_DARK := Color(0.49, 0.37, 0.14, 1.0)
const TEXT := Color(0.94, 0.89, 0.71, 1.0)
const MUTED := Color(0.68, 0.64, 0.48, 1.0)


func _ready() -> void:
	add_theme_constant_override("separation", 9)
	alignment = BoxContainer.ALIGNMENT_CENTER
	_add_heading()

	for child in get_children():
		if child is Button:
			_style_button(child, false)
		elif child is HBoxContainer:
			child.add_theme_constant_override("separation", 8)
			for audio_button in child.get_children():
				if audio_button is Button:
					_style_button(audio_button, true)

	queue_redraw()


func _draw() -> void:
	var panel_rect := Rect2(Vector2.ZERO, size)
	draw_rect(panel_rect, BG)
	draw_rect(panel_rect.grow(-1.0), GOLD_DARK, false, 2.0)


func _add_heading() -> void:
	var heading := Label.new()
	heading.name = "PauseMenuHeading"
	heading.text = "HEIST PAUSED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.custom_minimum_size.y = 34
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 21)
	heading.add_theme_color_override("font_color", GOLD)
	add_child(heading)
	move_child(heading, 0)

	var divider := ColorRect.new()
	divider.name = "PauseMenuDivider"
	divider.color = GOLD_DARK
	divider.custom_minimum_size = Vector2(0, 2)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(divider)
	move_child(divider, 1)


func _style_button(button: Button, compact: bool) -> void:
	button.custom_minimum_size = Vector2(0, 38 if compact else 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 13 if compact else 15)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _button_style(BG, GOLD_DARK))
	button.add_theme_stylebox_override(
		"hover",
		_button_style(Color(0.16, 0.14, 0.085, 1.0), GOLD)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_button_style(Color(0.20, 0.17, 0.09, 1.0), GOLD)
	)
	button.add_theme_stylebox_override("focus", _button_style(BG, GOLD))


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(0)
	style.content_margin_left = 8
	style.content_margin_top = 5
	style.content_margin_right = 8
	style.content_margin_bottom = 5
	return style


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		visible = !visible
		if visible and is_instance_valid(owner) and owner.has_method("stop_tool_work_sfx"):
			owner.stop_tool_work_sfx()
		get_tree().paused = visible
		owner.active_burglar.bag.visible = false
		get_node("/root/Control/GUI/CaughtMessage").visible = false
