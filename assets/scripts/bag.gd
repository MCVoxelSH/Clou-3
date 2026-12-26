extends SubViewportContainer

const PagedGrid = preload("res://assets/scripts/UI/paged_grid.gd")

var shown: bool = false

## Anzahl der Items, die gleichzeitig sichtbar sind.
@export_range(1, 999, 1) var items_per_page: int = 12
## Spalten des 3D-Inventars. Das bisherige Layout verwendet sechs Spalten.
@export_range(1, 99, 1) var grid_columns: int = 6

## Positionierung wie im bisherigen Inventar.
@export var item_start_x: float = -4.0
@export var item_start_y: float = 1.1
@export var item_start_z: float = -2.5
@export var horizontal_spacing: float = 1.5
@export var vertical_spacing: float = 1.0

@onready var inventory_camera: Camera3D = $SubViewport/Camera
@onready var inventory_background: MeshInstance3D = $SubViewport/Camera/Background

var paged_grid = PagedGrid.new()


func _ready() -> void:
	size = Vector2(2560, 512)
	mouse_filter = MOUSE_FILTER_IGNORE
	paged_grid.items_per_page = items_per_page

	# Der Hintergrund ist im bisherigen Inventar standardmäßig ausgeblendet.
	# Er wird beim Öffnen separat eingeblendet (siehe show_inventory()).
	inventory_background.visible = false


func _process(_delta: float) -> void:
	if !shown:
		return

	# Aktualisieren, falls während des geöffneten Inventars Items hinzukommen
	# oder entfernt werden.
	var current_items := _get_inventory_items()
	if current_items != paged_grid.items:
		paged_grid.set_items(current_items)
		_apply_current_page()


func refresh(reset_page: bool = false) -> void:
	paged_grid.items_per_page = items_per_page
	paged_grid.set_items(_get_inventory_items(), reset_page)
	_apply_current_page()


func show_inventory() -> void:
	shown = true
	_set_background_visible(true)
	refresh()


func hide_inventory() -> void:
	shown = false
	_hide_inventory_items()
	_set_background_visible(false)


func next_page() -> bool:
	if !paged_grid.next_page():
		return false

	_apply_current_page()
	return true


func previous_page() -> bool:
	if !paged_grid.previous_page():
		return false

	_apply_current_page()
	return true


func get_page_number() -> int:
	return paged_grid.get_current_page_number()


func get_page_count() -> int:
	return paged_grid.get_page_count()


func _get_inventory_items() -> Array:
	var result: Array = []
	var control = get_node_or_null("/root/Control")
	var selected_item = control.selected_tool if control else null

	for child in inventory_camera.get_children():
		if child.is_in_group("Item") and child != selected_item:
			result.append(child)

	return result


func _apply_current_page() -> void:
	_hide_inventory_items()

	if !shown:
		return

	var page_items := paged_grid.get_current_page_items()
	var safe_columns := maxi(grid_columns, 1)

	for index in page_items.size():
		var item = page_items[index]
		if !is_instance_valid(item):
			continue

		var column := index % safe_columns
		var row := int(index / safe_columns)

		item.global_position = Vector3(
			item_start_x + column * horizontal_spacing,
			item_start_y - row * vertical_spacing,
			item_start_z
		)
		item.global_rotation = Vector3.ZERO
		var control = get_node_or_null("/root/Control")
		if control:
			item.rotation.y = control.inventory_item_rotation
		item.visible = true


func _hide_inventory_items() -> void:
	# Ein ausgewähltes Item bleibt sichtbar, weil es anschließend am Cursor hängt.
	var control = get_node_or_null("/root/Control")
	var selected_item = control.selected_tool if control else null

	for child in inventory_camera.get_children():
		if child.is_in_group("Item") and child != selected_item:
			child.visible = false


func _set_background_visible(make_visible: bool) -> void:
	# Background ist das erste Child der Camera, nicht selbst ein Inventar-Item.
	# Das alte control.gd hat ihn beim Öffnen auf diese Position gesetzt und
	# seine Sichtbarkeit unabhängig von den Items umgeschaltet.
	if !is_instance_valid(inventory_background):
		return

	if make_visible:
		inventory_background.global_position = Vector3(0.0, 0.0, -3.5)

	inventory_background.visible = make_visible


func _input(event: InputEvent) -> void:
	if !shown:
		return

	# PageUp/PageDown wechseln Seiten, ohne die normalen Pfeiltasten des Spiels
	# für die Navigation zu belegen. Das Mausrad funktioniert ebenfalls.
	if event is InputEventKey and event.pressed and !event.echo:
		if event.keycode == KEY_PAGEUP:
			previous_page()
			get_viewport().set_input_as_handled()
			return

		if event.keycode == KEY_PAGEDOWN:
			next_page()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			previous_page()
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			next_page()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
		var control = get_node("/root/Control")

		if control.highlighted_object != null:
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
