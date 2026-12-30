extends SubViewportContainer

const PagedGrid = preload("res://assets/scripts/UI/paged_grid.gd")

signal page_changed(current_page: int, page_count: int)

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

# Der Planungsbildschirm verwendet genau einen Bag-Viewport für mehrere Kontexte.
# Die normalen Burglar-Bags bleiben im normalen Item-Modus.
var _preview_mode := false
var _preview_factory: Callable
var _preview_items: Array[Node3D] = []
var _preview_rotation := 0.0
var _hovered_inventory_item: Node3D


func _ready() -> void:
	size = Vector2(2560, 512)
	mouse_filter = MOUSE_FILTER_IGNORE
	paged_grid.items_per_page = items_per_page
	paged_grid.page_changed.connect(_on_paged_grid_page_changed)

	# Der Hintergrund ist im bisherigen Inventar standardmäßig ausgeblendet.
	# Er wird beim Öffnen separat eingeblendet (siehe show_inventory()).
	inventory_background.visible = false


func _process(_delta: float) -> void:
	if !shown or _preview_mode:
		return

	# Aktualisieren, falls während des geöffneten Inventars Items hinzukommen
	# oder entfernt werden.
	var current_items := _get_inventory_items()
	if current_items != paged_grid.items:
		paged_grid.set_items(current_items)
		_apply_current_page()

	# Hover und Klick verwenden dieselbe zuverlässige Inventar-Abfrage.
	var hovered_item := _get_inventory_item_under_mouse()
	if hovered_item != _hovered_inventory_item:
		_set_inventory_hover(hovered_item)


func set_preview_entries(entries: Array, factory: Callable, reset_page: bool = true) -> void:
	# Ersetzt nur den Inhalt des gemeinsamen Auswahl-Bags. Die normalen Bags
	# der Burglar bleiben davon unberührt.
	_preview_mode = true
	_preview_factory = factory
	shown = true
	_set_background_visible(true)

	paged_grid.items_per_page = maxi(items_per_page, 1)
	paged_grid.set_items(entries, reset_page)
	_apply_current_page()


func get_current_page_items() -> Array:
	return paged_grid.get_current_page_items()


func set_preview_rotation(value: float) -> void:
	_preview_rotation = value

	if not _preview_mode:
		return

	for item in _preview_items:
		if not is_instance_valid(item):
			continue

		var total_rotation := float(item.get_meta("inventory_base_rotation", 0.0)) + _preview_rotation
		var slot_position: Vector3 = item.get_meta(
			"inventory_slot_position",
			item.global_position
		)
		var bounds_center: Vector3 = item.get_meta(
			"inventory_bounds_center",
			Vector3.ZERO
		)
		var fit_scale := float(item.get_meta("inventory_fit_scale", 1.0))

		item.global_rotation = Vector3.ZERO
		item.rotation.y = total_rotation
		item.global_position = slot_position - (
			Basis(Vector3.UP, total_rotation) * bounds_center
		) * fit_scale


func _on_paged_grid_page_changed(current_page: int, page_count: int) -> void:
	var visible_page := current_page + 1 if page_count > 0 else 0
	page_changed.emit(visible_page, page_count)


func _clear_preview_items() -> void:
	for item in _preview_items:
		if not is_instance_valid(item):
			continue

		if item.get_parent() != null:
			item.get_parent().remove_child(item)
		item.queue_free()

	_preview_items.clear()


func refresh(reset_page: bool = false) -> void:
	paged_grid.items_per_page = items_per_page
	paged_grid.set_items(_get_inventory_items(), reset_page)
	_apply_current_page()


func show_inventory() -> void:
	shown = true
	_set_background_visible(true)
	refresh()


func hide_inventory() -> void:
	_clear_inventory_hover()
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
	if _preview_mode:
		var valid_previews: Array = []
		for item in _preview_items:
			if is_instance_valid(item):
				valid_previews.append(item)
		return valid_previews

	var result: Array = []
	var control = get_node_or_null("/root/Control")
	var selected_item = control.selected_tool if control else null

	for child in inventory_camera.get_children():
		if child.is_in_group("Item") and child != selected_item:
			result.append(child)

	return result


func _apply_current_page() -> void:
	_clear_inventory_hover()
	_hide_inventory_items()

	if !shown:
		return

	if _preview_mode:
		_clear_preview_items()

	var page_items := paged_grid.get_current_page_items()
	var safe_columns := maxi(grid_columns, 1)

	for index in page_items.size():
		var item: Node3D

		if _preview_mode:
			if not _preview_factory.is_valid():
				continue

			var created_item: Variant = _preview_factory.call(page_items[index])
			if not created_item is Node3D:
				if created_item is Node:
					(created_item as Node).queue_free()
				continue

			item = created_item as Node3D
			inventory_camera.add_child(item)
			_preview_items.append(item)
		else:
			item = page_items[index] as Node3D

		if not is_instance_valid(item):
			continue

		var column := index % safe_columns
		var row := int(index / safe_columns)
		var item_position := Vector3(
			item_start_x + column * horizontal_spacing,
			item_start_y - row * vertical_spacing,
			item_start_z
		)

		item.global_position = item_position
		item.global_rotation = Vector3.ZERO

		if _preview_mode:
			var total_rotation := float(item.get_meta("inventory_base_rotation", 0.0)) + _preview_rotation
			var bounds_center: Vector3 = item.get_meta(
				"inventory_bounds_center",
				Vector3.ZERO
			)
			var fit_scale := float(item.get_meta("inventory_fit_scale", 1.0))

			item.set_meta("inventory_slot_position", item_position)
			item.rotation.y = total_rotation
			item.global_position = item_position - (
				Basis(Vector3.UP, total_rotation) * bounds_center
			) * fit_scale
		else:
			var control = get_node_or_null("/root/Control")
			if control:
				item.rotation.y = control.inventory_item_rotation

		if not _preview_mode:
			var item_area := item.get("area") as CollisionObject3D
			if item_area != null:
				item_area.process_mode = ProcessMode.PROCESS_MODE_INHERIT

		item.visible = true

		if not _preview_mode:
			_fit_inventory_item_pick_area(item)


func _hide_inventory_items() -> void:
	if _preview_mode:
		for item in _preview_items:
			if is_instance_valid(item):
				item.visible = false
		return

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


func _get_inventory_item_under_mouse() -> Node3D:
	if not is_instance_valid(inventory_camera) or size.x <= 0.0 or size.y <= 0.0:
		return null

	var local_mouse_position: Vector2 = get_local_mouse_position()
	if (
		local_mouse_position.x < 0.0
		or local_mouse_position.y < 0.0
		or local_mouse_position.x > size.x
		or local_mouse_position.y > size.y
	):
		return null

	var item_viewport := inventory_camera.get_viewport()
	var viewport_size: Vector2 = item_viewport.get_visible_rect().size
	var viewport_position := Vector2(
		local_mouse_position.x / size.x * viewport_size.x,
		local_mouse_position.y / size.y * viewport_size.y
	)
	var ray_origin := inventory_camera.project_ray_origin(viewport_position)
	var ray_end := ray_origin + inventory_camera.project_ray_normal(viewport_position) * 100.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collide_with_areas = true

	var excluded_rids: Array[RID] = []
	var space_state := inventory_camera.get_world_3d().direct_space_state
	for ray_attempt in range(8):
		query.exclude = excluded_rids
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			return null

		var current := hit["collider"] as Node
		while current != null:
			if (
				current is Node3D
				and current.is_in_group("Item")
				and current.is_visible_in_tree()
				and inventory_camera.is_ancestor_of(current)
			):
				return current as Node3D
			current = current.get_parent()

		var collider := hit["collider"] as CollisionObject3D
		if collider == null:
			return null

		var collider_rid := collider.get_rid()
		if excluded_rids.has(collider_rid):
			return null
		excluded_rids.append(collider_rid)

	return null


func _set_inventory_hover(item: Node3D) -> void:
	if _hovered_inventory_item == item:
		return

	if is_instance_valid(_hovered_inventory_item):
		if _hovered_inventory_item.has_method("_on_area_3d_mouse_exited"):
			_hovered_inventory_item.call("_on_area_3d_mouse_exited")

	_hovered_inventory_item = item

	if is_instance_valid(_hovered_inventory_item):
		if _hovered_inventory_item.has_method("_on_area_3d_mouse_entered"):
			_hovered_inventory_item.call("_on_area_3d_mouse_entered")


func _clear_inventory_hover() -> void:
	_set_inventory_hover(null)


func _fit_inventory_item_pick_area(item: Node3D) -> void:
	var item_area := item.get("area") as Area3D
	if item_area == null:
		return

	var collision_shape := item_area.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision_shape == null:
		return

	var bounds := AABB()
	var has_bounds := false
	var pending: Array[Node] = [item]

	while not pending.is_empty():
		var current: Node = pending.pop_back()

		if current is MeshInstance3D:
			var mesh_instance: MeshInstance3D = current as MeshInstance3D
			if mesh_instance.mesh != null and mesh_instance.is_visible_in_tree():
				var area_local_transform: Transform3D = (
					item_area.global_transform.affine_inverse()
					* mesh_instance.global_transform
				)
				var mesh_bounds: AABB = area_local_transform * mesh_instance.get_aabb()

				if has_bounds:
					bounds = bounds.merge(mesh_bounds)
				else:
					bounds = mesh_bounds
					has_bounds = true

		for child in current.get_children():
			pending.append(child)

	if not has_bounds:
		return

	# Kleine Zusatzfläche macht auch dünne Werkzeuge zuverlässig anklickbar.
	bounds = bounds.grow(0.06)

	var pick_shape := BoxShape3D.new()
	pick_shape.size = bounds.size
	collision_shape.shape = pick_shape
	collision_shape.position = bounds.get_center()
	collision_shape.rotation = Vector3.ZERO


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
		# Der gemeinsame Planungs-Bag verarbeitet das Mausrad nur unter dem
		# Mauszeiger. An den Seitengrenzen bleibt das Event unbehandelt, damit
		# das übergeordnete Pre-Heist-Menü darauf reagieren kann.
		if _preview_mode:
			if not get_global_rect().has_point(event.position):
				return

			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				if previous_page():
					get_viewport().set_input_as_handled()
				return

			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if next_page():
					get_viewport().set_input_as_handled()
				return
		else:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				previous_page()
				get_viewport().set_input_as_handled()
				return

			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				next_page()
				get_viewport().set_input_as_handled()
				return

	# Im Vorschau-Modus wählt der Planungsbildschirm über transparente
	# Inventar-Slot-Hitboxen aus. Die normale Item-Auswahl bleibt unangetastet.
	if _preview_mode:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
		var control = get_node("/root/Control")
		var clicked_item := _get_inventory_item_under_mouse()

		if clicked_item != null:
			if control.selected_tool != clicked_item:
				control.selected_tool = clicked_item
				control.highlighted_object = null
				get_viewport().set_input_as_handled()
				control._on_bag_button_up()

				var selected_area := control.selected_tool.get("area") as CollisionObject3D
				if selected_area != null:
					selected_area.process_mode = ProcessMode.PROCESS_MODE_DISABLED
			else:
				get_viewport().set_input_as_handled()
			return

		if control.highlighted_object != null:
			if control.highlighted_object.is_in_group("burglar_in_burglar_switcher"):
				var index := 0
				for child in control.burglar_switcher.get_child(0).get_child(0).get_children():
					if child == control.highlighted_object:
						control.switch_to_actor(index)
						control._on_burglar_switcher_button_up()
						control.highlighted_object = null
						get_viewport().set_input_as_handled()
						return
					index += 1
