extends SubViewportContainer

const PagedGridModel = preload("res://assets/scripts/UI/paged_grid.gd")

signal page_changed(current_page: int, page_count: int)

@export_range(1, 999, 1) var items_per_page := 12
@export_range(1, 12, 1) var columns := 6
@export var horizontal_spacing := 1.5
@export var vertical_spacing := 1.0

var shown := false
var paged_grid = PagedGridModel.new()

@onready var preview_camera: Camera3D = $SubViewport/Camera
@onready var background: Node3D = $SubViewport/Camera/Background


func _ready() -> void:
	size = Vector2(2560, 512)
	mouse_filter = MOUSE_FILTER_IGNORE

	paged_grid.items_per_page = maxi(items_per_page, 1)
	paged_grid.page_changed.connect(_on_paged_grid_page_changed)


func _process(_delta: float) -> void:
	if !shown:
		return

	# Items können zur Laufzeit hinzukommen oder das Inventar verlassen.
	# Nur bei einer tatsächlichen Änderung wird die sichtbare Seite neu aufgebaut.
	var current_items := _get_inventory_items()
	if current_items != paged_grid.items:
		paged_grid.set_items(current_items)
		_apply_current_page()


func set_inventory_shown(value: bool) -> void:
	shown = value
	_set_background_visible(value)
	refresh_inventory()


func refresh_inventory() -> void:
	paged_grid.set_items(_get_inventory_items())
	_apply_current_page()


func _get_inventory_items() -> Array:
	var result: Array = []
	var control = get_node_or_null("/root/Control")

	if control == null or !is_instance_valid(preview_camera):
		return result

	for child in preview_camera.get_children():
		if child is Node3D and child.is_in_group("Item") and child != control.selected_tool:
			result.append(child)

	return result


func _set_background_visible(value: bool) -> void:
	if !is_instance_valid(background):
		return

	if value:
		# Das Background-Mesh ist das erste Child der Camera und kein Inventar-Item.
		# Seine Position wurde zuvor beim Öffnen des Inventars gesetzt.
		background.global_position = Vector3(0.0, 0.0, -3.5)

	background.visible = value


func _apply_current_page() -> void:
	# Zuerst alle Inventar-Items ausblenden. Der Background wird separat behandelt.
	for item in paged_grid.items:
		if is_instance_valid(item):
			item.visible = false

	if !shown:
		return

	var page_items := paged_grid.get_current_page_items()
	var total_width := 4.0

	for index in range(page_items.size()):
		var item = page_items[index]
		if !is_instance_valid(item):
			continue

		var column := index % maxi(columns, 1)
		var row := floori(float(index) / float(maxi(columns, 1)))
		var horizontal_distance := -total_width + float(column) * horizontal_spacing

		item.global_position = Vector3(
			horizontal_distance / 1.75,
			1.1 - float(row) * vertical_spacing,
			-2.5
		)
		item.global_rotation = Vector3.ZERO
		# Neue Seiten übernehmen denselben Rotationswinkel wie die bisherige Seite.
		item.rotation.y = get_node("/root/Control").inventory_item_rotation
		item.visible = true


func next_page() -> void:
	if paged_grid.next_page():
		_apply_current_page()


func previous_page() -> void:
	if paged_grid.previous_page():
		_apply_current_page()


func _on_paged_grid_page_changed(current_page: int, page_count: int) -> void:
	page_changed.emit(current_page + 1, page_count)


func _input(event: InputEvent) -> void:
	if !shown:
		return

	# PageUp/PageDown blättern unabhängig von der Mausposition.
	if event is InputEventKey and event.pressed and !event.echo:
		if event.keycode == KEY_PAGEDOWN:
			next_page()
			get_viewport().set_input_as_handled()
			return

		if event.keycode == KEY_PAGEUP:
			previous_page()
			get_viewport().set_input_as_handled()
			return

	# Das Mausrad blättert nur, wenn sich der Mauszeiger über dem Inventar befindet.
	if event is InputEventMouseButton and event.pressed:
		if get_global_rect().has_point(event.position):
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				next_page()
				get_viewport().set_input_as_handled()
				return

			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				previous_page()
				get_viewport().set_input_as_handled()
				return

	# Bestehende Item-Auswahl per Mausklick bleibt erhalten.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
		var control = get_node_or_null("/root/Control")
		if control == null or control.highlighted_object == null:
			return

		if control.highlighted_object.is_in_group("Item"):
			if control.selected_tool != control.highlighted_object:
				control.selected_tool = control.highlighted_object
				control.highlighted_object = null
				control._on_bag_button_up()
				control.selected_tool.area.process_mode = ProcessMode.PROCESS_MODE_DISABLED
				return

		elif control.highlighted_object.is_in_group("burglar_in_burglar_switcher"):
			var index := 0
			for child in control.burglar_switcher.get_child(0).get_child(0).get_children():
				if child == control.highlighted_object:
					control.switch_to_actor(index)
					control._on_burglar_switcher_button_up()
					control.highlighted_object = null
					return
				index += 1
