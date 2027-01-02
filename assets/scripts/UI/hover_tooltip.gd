extends CanvasLayer
## Lightweight mouse-following tooltip layer shared by the planning menu and heist.

const BACKGROUND := Color(0.018, 0.025, 0.022, 0.97)
const BORDER := Color(0.70, 0.54, 0.20, 1.0)
const HEADING_COLOR := Color(0.95, 0.79, 0.35, 1.0)
const BODY_COLOR := Color(0.94, 0.91, 0.78, 1.0)

var _panel: PanelContainer
var _heading: Label
var _body: Label
var _follow_mouse := true
var _pinned_node_id := 0
var _anchor_node: Node3D

const PLAYER_TOOLTIP_HEIGHT := 1.8
const PLAYER_TOOLTIP_GAP := 12.0


func _ready() -> void:
	layer = 100
	_build_panel()


func _process(_delta: float) -> void:
	if not is_instance_valid(_panel) or not _panel.visible:
		return

	if _follow_mouse:
		_update_position()
	elif is_instance_valid(_anchor_node):
		_update_anchor_position()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(340.0, 0.0)
	_panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 9)
	_panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 5)
	margin.add_child(layout)

	_heading = Label.new()
	_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heading.add_theme_font_size_override("font_size", 16)
	_heading.add_theme_color_override("font_color", HEADING_COLOR)
	layout.add_child(_heading)

	_body = Label.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.custom_minimum_size.x = 310.0
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_size_override("font_size", 12)
	_body.add_theme_color_override("font_color", BODY_COLOR)
	layout.add_child(_body)

	_panel.visible = false


func show_tooltip(
	title: String,
	description: String,
	follow_mouse: bool = true,
	anchor_node: Node3D = null
) -> void:
	if not is_instance_valid(_panel):
		return

	_anchor_node = anchor_node
	_follow_mouse = follow_mouse and not is_instance_valid(_anchor_node)
	_pinned_node_id = 0
	_heading.text = title
	_body.text = description
	_panel.visible = true

	if is_instance_valid(_anchor_node):
		_update_anchor_position()
	else:
		_update_position()


func hide_tooltip() -> void:
	if is_instance_valid(_panel):
		_panel.visible = false
	_follow_mouse = true
	_pinned_node_id = 0
	_anchor_node = null


func hide_actor_message(anchor_node: Node3D, message: String) -> void:
	if not is_instance_valid(_panel) or not _panel.visible:
		return
	if not is_instance_valid(_body):
		return

	# Do not hide a different tooltip or a newer message for another actor.
	if _anchor_node == anchor_node and _body.text == message:
		hide_tooltip()


func is_node_tooltip_pinned() -> bool:
	return is_instance_valid(_panel) and _panel.visible and not _follow_mouse and _pinned_node_id != 0


func show_node_tooltip(
	object: Node,
	keep_visible_on_mouse_exit: bool = true,
	anchor_node: Node3D = null
) -> void:
	if not is_instance_valid(object):
		hide_tooltip()
		return

	var title := String(object.name)
	if _has_property(object, "unique_name"):
		var unique_name := String(object.get("unique_name"))
		if not unique_name.is_empty():
			title = unique_name

	var lines := PackedStringArray()
	var object_type := _get_int_property(object, "object_type", -1)

	if _has_property(object, "tool_efficencies"):
		lines.append("Tool")
		_append_efficiencies(lines, "Effectiveness", object.get("tool_efficencies"), [
			"Lockpicking", "Safecracking", "Alarm systems"
		])
		_append_efficiencies(lines, "Material efficiency", object.get("material_efficencies"), [
			"Wood", "Metal", "Glass", "Alarm systems"
		])
		_append_efficiencies(lines, "Noise", object.get("loudness"), [
			"Wood", "Metal", "Glass", "Alarm systems"
		])
		if _has_property(object, "weight"):
			lines.append("Weight: %s kg" % _format_number(float(object.get("weight"))))
		if _has_property(object, "value") and float(object.get("value")) > 0.0:
			lines.append("Value: $%s" % _format_number(float(object.get("value"))))
		if _has_property(object, "wld_strength") and float(object.get("wld_strength")) != 0.0:
			lines.append("Original strength: %s" % _format_number(float(object.get("wld_strength"))))
		if _has_property(object, "wld_source_model_id") and int(object.get("wld_source_model_id")) >= 0:
			lines.append("Original WLD model ID: %d" % int(object.get("wld_source_model_id")))
		var inventory := get_node_or_null("/root/PlayerInventory")
		var tool_id := _get_tool_id(String(object.name))
		if inventory != null and inventory.has_method("get_tool_count") and tool_id != "":
			lines.append("Available quantity: %d" % int(inventory.call("get_tool_count", tool_id)))
		lines.append("Uses remaining: unlimited (tool uses are not consumed by the current system).")
	elif _has_property(object, "is_guard"):
		lines.append("Guard" if bool(object.get("is_guard")) else "Burglar")
		if _has_property(object, "speed"):
			lines.append("Speed: %s" % _format_number(float(object.get("speed"))))
		if _has_property(object, "max_capacity"):
			lines.append("Carry capacity: %s kg" % _format_number(float(object.get("max_capacity"))))
		if bool(object.get("is_guard")) and _has_property(object, "hearing"):
			lines.append("Hearing: %s%%" % _format_number(float(object.get("hearing")) * 100.0))
	elif object_type == 6 or (_has_property(object, "max_capacity") and _has_property(object, "current_load")):
		lines.append("Getaway vehicle")
		if _has_property(object, "speed"):
			lines.append("Speed: %s" % _format_number(float(object.get("speed"))))
		if _has_property(object, "max_capacity"):
			lines.append("Cargo capacity: %s kg" % _format_number(float(object.get("max_capacity"))))
		if _has_property(object, "current_load"):
			lines.append("Current load: %s kg" % _format_number(float(object.get("current_load"))))
		lines.append("Vehicle weight is not defined in the vehicle data.")
	elif _has_property(object, "value") and _has_property(object, "weight"):
		lines.append("Loot")
		lines.append("Value: $%s" % _format_number(float(object.get("value"))))
		lines.append("Weight: %s kg" % _format_number(float(object.get("weight"))))
	elif _has_property(object, "skills") and _has_property(object, "speed"):
		lines.append("Crew member")
		lines.append("Speed: %s" % _format_number(float(object.get("speed"))))
		if _has_property(object, "max_capacity"):
			lines.append("Carry capacity: %s kg" % _format_number(float(object.get("max_capacity"))))
		_append_efficiencies(lines, "Skills", object.get("skills"), [
			"Lockpicking", "Safecracking", "Alarm systems"
		])

	if object_type >= 0:
		var object_types := [
			"Door", "Window", "Switch", "Container", "Loot", "Other",
			"Vehicle", "Camera", "Alarm", "Noise detector", "Tool / item",
			"Dropped item"
		]
		if object_type < object_types.size() and lines.is_empty():
			lines.append(object_types[object_type])

	if _has_property(object, "object_material"):
		var materials := ["Wood", "Metal", "Glass", "Alarm systems"]
		var material_index := _get_int_property(object, "object_material", -1)
		if material_index >= 0 and material_index < materials.size():
			lines.append("Material: " + materials[material_index])

	if _has_property(object, "lock_type"):
		var lock_types := ["Lock", "Safe", "Alarm", "None"]
		var lock_index := _get_int_property(object, "lock_type", -1)
		if lock_index >= 0 and lock_index < lock_types.size() and lock_index < 3:
			lines.append("Security type: " + lock_types[lock_index])

	if _has_property(object, "is_breakable") and bool(object.get("is_breakable")):
		lines.append("Breakable")
	if _has_property(object, "damaged") and bool(object.get("damaged")):
		lines.append("Already damaged")

	if lines.is_empty():
		lines.append("No additional information available.")

	var keep_position := (
		is_instance_valid(_panel)
		and _panel.visible
		and not _follow_mouse
		and _pinned_node_id == object.get_instance_id()
		and _anchor_node == anchor_node
	)
	_heading.text = title
	_body.text = "\n".join(lines)
	_panel.visible = true
	_anchor_node = anchor_node
	_follow_mouse = false
	_pinned_node_id = object.get_instance_id() if keep_visible_on_mouse_exit else 0
	if is_instance_valid(_anchor_node):
		_update_anchor_position()
	elif not keep_position:
		_update_position()


func _append_efficiencies(
	lines: PackedStringArray,
	label: String,
	values: Variant,
	names: Array
) -> void:
	if not values is Array:
		return

	var entries := PackedStringArray()
	var count: int = mini(values.size(), names.size())
	for index in range(count):
		entries.append("%s %s%%" % [
			String(names[index]),
			_format_number(float(values[index]))
		])

	if not entries.is_empty():
		lines.append(label + ":")
		lines.append("  " + " · ".join(entries))


func _has_property(object: Object, property_name: String) -> bool:
	for property_info in object.get_property_list():
		if String(property_info.get("name", "")) == property_name:
			return true
	return false


func _get_int_property(object: Object, property_name: String, default_value: int = -1) -> int:
	if not _has_property(object, property_name):
		return default_value

	var value: Variant = object.get(property_name)
	if value == null:
		return default_value

	match typeof(value):
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return int(value)
		TYPE_BOOL:
			return int(value)
		TYPE_STRING:
			var string_value := String(value)
			if string_value.is_valid_int():
				return string_value.to_int()
			if string_value.is_valid_float():
				return int(string_value.to_float())

	return default_value


func _get_tool_id(node_name: String) -> String:
	match node_name.to_lower().replace("_", "").replace(" ", ""):
		"crowbar":
			return "Crowbar"
		"solderingiron":
			return "SolderingIron"
		"axe":
			return "Axe"
		"drill":
			return "Drill"
		"lockpick":
			return "Lockpick"
		"handdrill":
			return "HandDrill"
	return ""


func _format_number(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")


func _update_anchor_position() -> void:
	if not is_instance_valid(_panel) or not is_instance_valid(_anchor_node):
		return

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return

	var anchor_position := _anchor_node.global_position
	if _has_property(_anchor_node, "mesh_root"):
		var mesh_root := _anchor_node.get("mesh_root") as Node3D
		if mesh_root != null:
			anchor_position = mesh_root.global_position

	anchor_position += Vector3.UP * 1.5 * PLAYER_TOOLTIP_HEIGHT
	if camera.is_position_behind(anchor_position):
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var screen_position := camera.unproject_position(anchor_position)
	var panel_size := _panel.get_combined_minimum_size()
	_panel.size = panel_size

	var position := Vector2(
		screen_position.x - panel_size.x * 0.5,
		screen_position.y - panel_size.y - PLAYER_TOOLTIP_GAP
	)
	position.x = clampf(position.x, 0.0, maxf(viewport_size.x - panel_size.x, 0.0))
	position.y = clampf(position.y, 0.0, maxf(viewport_size.y - panel_size.y, 0.0))
	_panel.position = position


func _update_position() -> void:
	if not is_instance_valid(_panel):
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var mouse_position := get_viewport().get_mouse_position()
	var panel_size := _panel.get_combined_minimum_size()
	_panel.size = panel_size

	var position := mouse_position + Vector2(18.0, 18.0)
	if position.x + panel_size.x > viewport_size.x:
		position.x = mouse_position.x - panel_size.x - 18.0
	if position.y + panel_size.y > viewport_size.y:
		position.y = mouse_position.y - panel_size.y - 18.0

	position.x = clampf(position.x, 0.0, maxf(viewport_size.x - panel_size.x, 0.0))
	position.y = clampf(position.y, 0.0, maxf(viewport_size.y - panel_size.y, 0.0))
	_panel.position = position


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.border_color = BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(0)
	style.content_margin_left = 4
	style.content_margin_top = 4
	style.content_margin_right = 4
	style.content_margin_bottom = 4
	return style
